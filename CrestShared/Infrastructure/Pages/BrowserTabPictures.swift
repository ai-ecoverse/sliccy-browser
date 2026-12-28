import Foundation
import ImageIO
import Observation
import UniformTypeIdentifiers

// MARK: - Types

/// One tab's picture, compressed, with its proportions.
struct BrowserTabPicture {
    // MARK: - Variables

    let data: Data
    /// Height over width.
    let aspectRatio: CGFloat
    let takenAt: Date

    // MARK: - Actions - Reading

    /// The size in pixels of the picture `source` reads, or nil when it reads
    /// none.
    static func pixelSize(of source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
            let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0
        else { return nil }
        return CGSize(width: width, height: height)
    }
}

extension BrowserTabPicture {
    /// The compressed picture `data` holds, as an archive kept it; nil when
    /// it holds none.
    init?(kept data: Data, takenAt: Date) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let size = Self.pixelSize(of: source)
        else { return nil }
        self.init(data: data, aspectRatio: size.height / size.width, takenAt: takenAt)
    }
}

/// Small pictures of the tabs one window's pages showed, which a tab's
/// preview card, a held tab's menu, the recent tabs and an iPhone's or iPad's
/// tab cards draw. They are kept in memory, and written only by the archive
/// an iPhone or iPad gives its standard windows, which decides which tabs it
/// may keep. The Mac and private browsing give none, so nothing they picture
/// is written anywhere.
///
/// A tab is pictured once it has shown on screen for a moment, again once it
/// has shown another page or its page has finished loading, and never more
/// often than `minimumGap`, while its page still draws, and once more as a
/// phone's page leaves for the tab list. Its picture keeps the top of the
/// page, as much as `shape` says, and stays when the tab goes to sleep, so its
/// card shows how it last looked, until the tab closes and can no longer be
/// brought back with Undo, or more recently pictured tabs take its place.
/// Nothing is pictured while nothing the window has draws pictures, as
/// `isWanted` tells, or while the Space is locked, and once nothing does,
/// every picture goes.
@MainActor
@Observable
final class BrowserTabPictures {
    // MARK: - Types

    /// A page whose pictures were let go of because what sites kept in it was
    /// cleared. It still shows what it showed before, so it is not pictured
    /// again until it has loaded anew.
    private struct ClearedPage {
        weak var page: BrowserPlatformPage?
        /// Whether the page was loading when last looked at.
        var isLoading: Bool
        /// Whether the page began a load since it was cleared.
        var hasBegunAnew = false
    }

    // MARK: - Static Variables

    /// The width each picture is taken at, in points.
    nonisolated static let width: CGFloat = 320
    /// How long a closed tab keeps its picture: a little longer than the
    /// notice that offers Undo for it shows, so a tab that comes back has it.
    static let undoGrace: Duration = BrowserRootMetrics.noticeLongestDuration + .seconds(1)
    /// Pictures of one tab are never taken closer together than this, so a
    /// page that rewrites its address as it is used, as a map does, is
    /// pictured at most this often. A change inside it is pictured once it
    /// passes.
    private static let minimumGap: TimeInterval = 10
    /// Pictures of one tab at one address are never taken closer together
    /// than this unless its page finished loading since, so going back and
    /// forth between tabs costs one picture each, not one per switch; the
    /// tab the recent tabs open over is pictured again as they open.
    private static let minimumInterval: TimeInterval = 30
    /// How many tabs keep a picture. The least recently pictured go first.
    private static let capacity = 100
    /// How much each picture is compressed, from 0 (most) to 1 (least).
    private nonisolated static let quality = 0.7
    /// The most memory the pictures decoded for cards take, in bytes.
    private static let cardMemory = 64 * 1024 * 1024
    /// Cards draw pictures decoded at a multiple of this width, in points, so
    /// a card that changes width a little keeps the one it has.
    private static let cardWidthStep: CGFloat = 32

    // MARK: - Variables

    private(set) var pictures: [UUID: BrowserTabPicture] = [:]
    @ObservationIgnored private weak var pages: (any BrowserPageOwner)?
    /// How much of each page a picture keeps, and how soon it is taken.
    @ObservationIgnored private let shape: BrowserTabPictureShape
    /// What keeps pictures from one launch to the next, where anything does.
    @ObservationIgnored private let archive: (any BrowserTabPictureArchiving)?
    /// Whether something the window has draws pictures.
    @ObservationIgnored private let wanted: @MainActor () -> Bool
    @ObservationIgnored private var isLocked: (@MainActor (SpaceModel) -> Bool)?
    /// When each tab was last pictured, and at which address.
    @ObservationIgnored private var lastCaptures: [UUID: (date: Date, url: String?)] = [:]
    /// Decoded platform images keyed by tab ID and capture timestamp so views
    /// do not re-decode compressed JPEGs on every render pass.
    @ObservationIgnored private var decodedImages: [UUID: (takenAt: Date, image: AnyObject)] = [:]
    /// The pictures cards draw, decoded at the size they draw them, by tab.
    @ObservationIgnored private let cardImages = NSCache<NSUUID, BrowserTabPictureImage>()
    /// When each tab that closed with a picture was found closed.
    @ObservationIgnored private var closings: [UUID: ContinuousClock.Instant] = [:]
    /// Counts the times pictures were let go of by request, so one that was
    /// being taken or read meanwhile is let go of too.
    @ObservationIgnored private var removals = 0
    /// The pages that show what they did before their pictures were cleared,
    /// by tab.
    @ObservationIgnored private var clearedPages: [UUID: ClearedPage] = [:]
    /// Counts the times `clearedPages` began to be watched, so only the last
    /// watch goes on.
    @ObservationIgnored private var clearedWatches = 0
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var pruning: Task<Void, Never>?

    /// Whether a feature that draws pictures is on.
    private var isWanted: Bool { wanted() }

    // MARK: - Initializers

    /// Pictures `pages`' tabs while `wanted` says something the window has
    /// draws them, reading what it reads so turning that off lets go of them.
    /// Each keeps as much of its page as `shape` says, and `archive` keeps the
    /// ones it may from one launch to the next.
    init(
        pages: any BrowserPageOwner, shape: BrowserTabPictureShape = .preview,
        archive: (any BrowserTabPictureArchiving)? = nil, wanted: @escaping @MainActor () -> Bool
    ) {
        self.pages = pages
        self.shape = shape
        self.archive = archive
        self.wanted = wanted
        cardImages.totalCostLimit = Self.cardMemory
        archive?.join(self)
    }

    // MARK: - Actions - Following

    /// Pictures the tabs the window shows once they have shown for a moment,
    /// each time it shows others, one of them goes to another page, or one
    /// of their pages comes back, as the shown tab's does after launch, or
    /// comes on screen, as a phone's does when its page comes up, and again
    /// once one of their pages finishes loading. `isLocked` tells a locked
    /// Space, whose tabs are never pictured.
    func follow(isLocked: @escaping @MainActor (SpaceModel) -> Bool) {
        guard self.isLocked == nil else { return }
        self.isLocked = isLocked
        settle()
        trackShownTabs()
        trackLoading()
        trackPreferences()
    }

    private func trackShownTabs() {
        guard let pages else { return }
        withObservationTracking {
            let presented = pages.presentedTabIDsAcrossWindows
            for tab in pages.browser.shownCards {
                _ = (tab.url, pages.host.residentTabIDs.contains(tab.id), presented.contains(tab.id))
            }
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.settle()
                self?.trackShownTabs()
            }
        }
    }

    /// Pictures the shown tabs again once none of their pages is loading
    /// any more, as a page half drawn when first pictured is drawn now.
    private func trackLoading() {
        withObservationTracking {
            _ = shownPagesLoading
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !shownPagesLoading { settle(refreshing: true) }
                trackLoading()
            }
        }
    }

    /// Whether a page of a tab the window shows is loading.
    private var shownPagesLoading: Bool {
        guard let pages, let space = pages.browser.shownSpace else { return false }
        return pages.browser.shownCards.contains { tab in
            let assignment = BrowserTabRuntimeAssignment(tabID: tab.id, spaceID: space.id, profileID: space.profileID)
            return pages.host.page(matching: assignment)?.live.isLoading == true
        }
    }

    /// Lets go of every picture once nothing draws them, and pictures what
    /// the window shows once something does again.
    private func trackPreferences() {
        withObservationTracking {
            _ = isWanted
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if isWanted { settle() } else { removeAll() }
                trackPreferences()
            }
        }
    }

    /// Pictures what the window shows after `delay`, or once it has settled,
    /// unless it shows something else by then, `refreshing` its pictures as
    /// `capture` does.
    private func settle(after delay: Duration? = nil, refreshing: Bool = false) {
        settling?.cancel()
        settling = Task { @MainActor [weak self, shape] in
            try? await Task.sleep(for: delay ?? shape.settleDelay)
            guard !Task.isCancelled, let self, let pages else { return }
            capture(pages.browser.shownCards.map(\.id), refreshing: refreshing)
        }
    }

    // MARK: - Actions - Capturing

    /// Pictures the tabs the window shows as its page leaves for the tab
    /// list, however lately they were pictured, so their cards show the pages
    /// as they were left. The page stays on screen while it shrinks into its
    /// card, and nothing waits for the picture: the engine takes it once the
    /// page next draws, it is compressed away from the main thread, and the
    /// card shows the last one until then.
    func captureLeaving() {
        guard let pages else { return }
        settling?.cancel()
        capture(pages.browser.shownCards.map(\.id), ignoringGaps: true)
    }

    /// Pictures `tabIDs` of the Space the window shows, when their pages are
    /// resident and on screen, as a web view draws only there. A tab pictured
    /// at the same address moments ago is skipped unless `refreshing`, and a
    /// change within `minimumGap` of its last picture waits until the gap
    /// passes, unless `ignoringGaps`. A page that turned out to draw nothing
    /// is pictured again the next time it shows.
    func capture(_ tabIDs: [UUID], refreshing: Bool = false, ignoringGaps: Bool = false) {
        guard isWanted, let pages, let isLocked, let space = pages.browser.shownSpace, !isLocked(space) else {
            return
        }
        let now = Date()
        let presented = pages.presentedTabIDsAcrossWindows
        var wait: TimeInterval?
        for tabID in tabIDs where presented.contains(tabID) && pages.host.residentTabIDs.contains(tabID) {
            let url = space.tabs.model(tabID)?.url
            if !ignoringGaps, let last = lastCaptures[tabID] {
                let elapsed = now.timeIntervalSince(last.date)
                guard elapsed >= Self.minimumGap else {
                    if refreshing || last.url != url { wait = min(wait ?? .infinity, Self.minimumGap - elapsed) }
                    continue
                }
                if !refreshing, last.url == url, elapsed < Self.minimumInterval { continue }
            }
            let assignment = BrowserTabRuntimeAssignment(tabID: tabID, spaceID: space.id, profileID: space.profileID)
            guard !holdsBack(tabID), let page = pages.host.page(matching: assignment) else { continue }
            lastCaptures[tabID] = (now, url)
            page.enginePage.capture(width: Self.width) { [weak self, shape, removals] png in
                guard let png else {
                    self?.forgetCapture(of: tabID, at: now)
                    return
                }
                Task { @MainActor [weak self] in
                    guard let picture = await Self.compressed(png, shape: shape, takenAt: now), let self, isWanted,
                        self.removals == removals, pictures[tabID].map({ $0.takenAt < now }) ?? true
                    else { return }
                    adopt(picture, of: tabID)
                    archive?.save(picture, of: tabID, from: self)
                }
            }
        }
        if let wait { settle(after: .seconds(wait), refreshing: refreshing) }
    }

    /// The capture of `tabID` begun at `date` came to nothing, so it counts
    /// for no gap.
    private func forgetCapture(of tabID: UUID, at date: Date) {
        guard lastCaptures[tabID]?.date == date else { return }
        lastCaptures[tabID] = nil
    }

    /// `png` as a compressed picture as tall as `shape` keeps, made off the
    /// main thread.
    private nonisolated static func compressed(
        _ png: Data, shape: BrowserTabPictureShape, takenAt: Date
    ) async -> BrowserTabPicture? {
        await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithData(png as CFData, nil),
                let whole = CGImageSourceCreateImageAtIndex(source, 0, nil), whole.width > 0
            else { return nil }
            let tallest = Int((CGFloat(whole.width) * shape.tallestAspectRatio).rounded())
            let image =
                whole.height > tallest
                ? whole.cropping(to: CGRect(x: 0, y: 0, width: whole.width, height: tallest)) ?? whole : whole
            let data = NSMutableData()
            guard
                let destination = CGImageDestinationCreateWithData(
                    data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
            else { return nil }
            CGImageDestinationAddImage(
                destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { return nil }
            return BrowserTabPicture(
                data: data as Data, aspectRatio: CGFloat(image.height) / CGFloat(image.width), takenAt: takenAt)
        }.value
    }

    // MARK: - Actions - Cards

    /// The picture of `tabID` for a card `width` points wide, decoded away
    /// from the main thread no larger than the card draws it. It comes from
    /// memory, or else from what the archive kept of the tab. Nil when there
    /// is none, or the tab's Space is locked. A card asks again when `pictures`
    /// holds another picture of its tab.
    func picture(for tabID: UUID, width: CGFloat) async -> BrowserTabPictureImage? {
        if let ready = readyPicture(for: tabID, width: width) { return ready }
        guard draws(tabID), width > 0 else { return nil }
        let removals = self.removals
        let decodedWidth = Self.decodedWidth(for: width)
        var kept = pictures[tabID]
        if kept == nil { kept = await archive?.picture(of: tabID) }
        guard let picture = kept else { return nil }
        let image = await Task.detached(priority: .userInitiated) {
            BrowserTabPictureImage(decoding: picture, width: decodedWidth)
        }.value
        // What was let go of meanwhile may have been this picture.
        guard self.removals == removals else { return await self.picture(for: tabID, width: width) }
        guard let image, draws(tabID) else { return nil }
        cardImages.setObject(image, forKey: tabID as NSUUID, cost: image.byteCount)
        if pictures[tabID] == nil { adopt(picture, of: tabID) }
        return image
    }

    /// The picture `picture(for:width:)` would answer, when it is decoded
    /// already, so a card that comes back on screen draws it at once.
    func readyPicture(for tabID: UUID, width: CGFloat) -> BrowserTabPictureImage? {
        guard draws(tabID), let picture = pictures[tabID], let image = cardImages.object(forKey: tabID as NSUUID),
            image.takenAt == picture.takenAt, image.width >= min(width, Self.width)
        else { return nil }
        return image
    }

    /// Whether a card may draw `tabID`: something draws pictures, and the
    /// Space that holds the tab is not locked.
    private func draws(_ tabID: UUID) -> Bool {
        guard isWanted, let space = pages?.browser.spaceModels.first(where: { $0.tabs.contains(tabID) }) else {
            return false
        }
        return !space.isLocked
    }

    /// The width a picture is decoded at for a card `width` points wide.
    private static func decodedWidth(for width: CGFloat) -> CGFloat {
        min((width / cardWidthStep).rounded(.up) * cardWidthStep, Self.width)
    }

    // MARK: - Actions - Keeping

    /// Keeps `picture` as the latest of `tabID`: one just taken, here or in
    /// another window, or one the archive kept.
    func adopt(_ picture: BrowserTabPicture, of tabID: UUID) {
        pictures[tabID] = picture
        decodedImages[tabID] = nil
        prune()
    }

    /// Returns the cached decoded image for `tabID` matching its current
    /// picture timestamp, decoding and storing it once on a miss.
    func cachedImage<ImageObject: AnyObject>(
        of tabID: UUID,
        decode: (Data) -> ImageObject?
    ) -> ImageObject? {
        guard let picture = pictures[tabID] else {
            decodedImages[tabID] = nil
            return nil
        }
        if let cached = decodedImages[tabID], cached.takenAt == picture.takenAt,
            let typed = cached.image as? ImageObject
        {
            return typed
        }
        guard let image = decode(picture.data) else { return nil }
        decodedImages[tabID] = (picture.takenAt, image)
        return image
    }

    /// Lets go of the pictures of tabs that closed, once Undo can no longer
    /// bring them back, and of the least recently pictured past `capacity`.
    private func prune() {
        guard let pages else { return }
        let open = Set(pages.browser.workspaceModel?.spaces.models.flatMap { $0.tabs.models.map(\.id) } ?? [])
        let now = ContinuousClock.now
        let closed = pictures.keys.filter { !open.contains($0) }
        closings = Dictionary(uniqueKeysWithValues: closed.map { ($0, closings[$0] ?? now) })
        var kept = pictures.filter { picture in closings[picture.key].map { now - $0 < Self.undoGrace } ?? true }
        if kept.keys.contains(where: { closings[$0] != nil }) { pruneAfterUndo() }
        if kept.count > Self.capacity {
            let newest = Set(kept.sorted { $0.value.takenAt > $1.value.takenAt }.prefix(Self.capacity).map(\.key))
            kept = kept.filter { newest.contains($0.key) }
        }
        guard kept.count != pictures.count else { return }
        pictures = kept
        lastCaptures = lastCaptures.filter { kept.keys.contains($0.key) }
        decodedImages = decodedImages.filter { kept.keys.contains($0.key) }
    }

    /// Prunes again once the tabs closed by now can no longer come back.
    private func pruneAfterUndo() {
        pruning?.cancel()
        pruning = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.undoGrace)
            guard !Task.isCancelled else { return }
            self?.prune()
        }
    }

    /// Lets go of the pictures of `tabIDs`, and of any being taken now, as
    /// when what their pages kept is cleared. Their pages still show what they
    /// did, so each is pictured again only once it has loaded anew.
    func forget(_ tabIDs: Set<UUID>) {
        removals += 1
        for tabID in tabIDs {
            lastCaptures[tabID] = nil
            decodedImages[tabID] = nil
            cardImages.removeObject(forKey: tabID as NSUUID)
            if let page = pages?.host.page(for: tabID) {
                clearedPages[tabID] = ClearedPage(page: page, isLoading: page.live.isLoading)
            }
        }
        if tabIDs.contains(where: { pictures[$0] != nil }) {
            pictures = pictures.filter { !tabIDs.contains($0.key) }
        }
        watchClearedPages()
    }

    /// Whether the page `tabID` shows is still the one its pictures were
    /// cleared of, so none is taken of it.
    func holdsBack(_ tabID: UUID) -> Bool {
        clearedPages[tabID].map { $0.page != nil && $0.page === pages?.host.page(for: tabID) } ?? false
    }

    /// Follows the loads of the cleared pages until each has loaded anew.
    private func watchClearedPages() {
        clearedWatches += 1
        guard !clearedPages.isEmpty else { return }
        withObservationTracking {
            for cleared in clearedPages.values { _ = cleared.page?.live.isLoading }
        } onChange: { [weak self, clearedWatches] in
            Task { @MainActor [weak self] in
                guard let self, self.clearedWatches == clearedWatches else { return }
                releaseLoadedPages()
                watchClearedPages()
            }
        }
    }

    /// Lets the cleared pages that finished a load begun since, or that went,
    /// be pictured again.
    private func releaseLoadedPages() {
        let held = clearedPages.count
        clearedPages = clearedPages.compactMapValues { cleared in
            guard let page = cleared.page else { return nil }
            var cleared = cleared
            let isLoading = page.live.isLoading
            if isLoading, !cleared.isLoading { cleared.hasBegunAnew = true }
            cleared.isLoading = isLoading
            return cleared.hasBegunAnew && !isLoading ? nil : cleared
        }
        if clearedPages.count < held, isLocked != nil { settle(refreshing: true) }
    }

    /// Releases decoded bitmaps on warning pressure and drops every kept
    /// picture on critical pressure.
    func relieveMemoryPressure(_ level: MemoryPressureLevel) {
        if level == .critical {
            removeAll()
        } else {
            decodedImages.removeAll()
            cardImages.removeAllObjects()
        }
    }

    /// Lets go of every picture, as when nothing draws them or a private
    /// window closes.
    func removeAll() {
        settling?.cancel()
        removals += 1
        cardImages.removeAllObjects()
        guard !pictures.isEmpty || !lastCaptures.isEmpty || !decodedImages.isEmpty else { return }
        pictures = [:]
        lastCaptures = [:]
        decodedImages = [:]
    }
}

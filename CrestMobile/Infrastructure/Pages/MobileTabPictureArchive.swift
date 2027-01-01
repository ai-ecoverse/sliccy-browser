import Foundation

/// Decides which tabs' pictures an iPhone or iPad keeps from one launch to the
/// next, and keeps no other.
///
/// A picture of a page may be a file only while its tab is one of
/// `allowedTabs`. The archive asks that again for each picture it is handed,
/// and follows it for the files there are, so a tab that closes, is saved or
/// pinned, whose Space is locked behind the person or deleted, or whose device
/// no longer shows the open tabs as cards with pictures loses its file without anything having to say so,
/// and the first look after a launch clears what an earlier run left. A tab
/// that closed keeps its file only until Undo can no longer bring it back.
/// Clearing what sites kept is the one thing the rule can't see, so the
/// archive is told; see `forgetPictures(ofProfile:on:)`.
@MainActor
final class MobileTabPictureArchive: BrowserTabPictureArchiving {
    // MARK: - Types

    /// A tab that closed with its picture kept: the Space it was open in, and
    /// when Undo can no longer bring it back.
    private struct Closing {
        let spaceID: UUID
        let ends: ContinuousClock.Instant
    }

    // MARK: - Variables

    /// The window whose workspace holds the tabs.
    private let browser: BrowserStore
    private let files: MobileTabPictureFiles
    /// Whether the open tabs of this device show as cards with pictures, by
    /// the look the person chose or on a half of a folded window.
    private let showsPictures: @MainActor () -> Bool
    /// The pictures each standard window keeps in memory.
    private let windows = NSHashTable<BrowserTabPictures>.weakObjects()
    /// The tabs that were allowed a file when that was last applied, each with
    /// its Space.
    private var applied: [UUID: UUID] = [:]
    private var closings: [UUID: Closing] = [:]

    /// The tabs whose pictures may be files, each with its Space: the open
    /// tabs of a standard workspace's Spaces that `mayKeepPictures` allows,
    /// while `showsPictures` says so. Nil while the workspace isn't there
    /// to tell.
    private var allowedTabs: [UUID: UUID]? {
        guard let workspace = browser.workspaceModel else { return nil }
        guard showsPictures(), !workspace.kind.isPrivate else { return [:] }
        var tabs: [UUID: UUID] = [:]
        for space in workspace.spaces.models where mayKeepPictures(of: space, in: workspace) {
            for tab in space.tabs.models where tab.placement == .current { tabs[tab.id] = space.id }
        }
        return tabs
    }

    // MARK: - Initializers

    init(browser: BrowserStore, files: MobileTabPictureFiles, showsPictures: @escaping @MainActor () -> Bool) {
        self.browser = browser
        self.files = files
        self.showsPictures = showsPictures
    }

    // MARK: - Actions - Following

    /// Has the files follow `allowedTabs`, now and each time it changes.
    func follow() {
        withObservationTracking {
            _ = allowedTabs
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.follow() }
        }
        apply()
    }

    /// Applies the rule now, to tabs that closed a moment ago too, and waits
    /// until the files match it, before the app may be suspended or a Space's
    /// data goes.
    func settle() async {
        apply(sparingClosedTabs: false)
        await files.flush()
    }

    /// Whether the pages of `space` may be kept as pictures: it is not being
    /// deleted, and nobody has to authenticate for it or for a Space that
    /// shares its group or its profile, which lock together.
    private func mayKeepPictures(of space: SpaceModel, in workspace: WorkspaceModel) -> Bool {
        let sharing = workspace.spaces.models.filter { $0.profileID == space.profileID } + space.groupMembers
        return !space.isDeleting && !space.isManaged && sharing.allSatisfy { !$0.settings.requiresAuthentication }
    }

    /// Brings the files in line with `allowedTabs`, `sparingClosedTabs` until
    /// Undo can no longer bring them back. A tab that becomes allowed has the
    /// picture a window holds of it kept.
    private func apply(sparingClosedTabs: Bool = true) {
        guard let allowed = allowedTabs, let workspace = browser.workspaceModel else { return }
        let closed = applied.filter { allowed[$0.key] == nil }
        if sparingClosedTabs, !closed.isEmpty { spare(closed) }
        closings = closings.filter { tabID, closing in
            sparingClosedTabs && showsPictures() && closing.ends > .now && !workspace.holdsOpen(tabID: tabID)
                && workspace.spaces.model(closing.spaceID).map { mayKeepPictures(of: $0, in: workspace) } == true
        }
        let joining = Set(allowed.keys).subtracting(applied.keys)
        applied = allowed
        files.keepOnly(Set(allowed.keys).union(closings.keys))
        for tabID in joining {
            let held = windows.allObjects.compactMap { $0.pictures[tabID] }
            if let latest = held.max(by: { $0.takenAt < $1.takenAt }) { files.write(latest, of: tabID) }
        }
    }

    /// Lets the files of `tabs` stay for as long as Undo may bring them back,
    /// should they have closed, and applies the rule again after.
    private func spare(_ tabs: [UUID: UUID]) {
        let ends = ContinuousClock.now + BrowserTabPictures.undoGrace
        for (tabID, spaceID) in tabs { closings[tabID] = Closing(spaceID: spaceID, ends: ends) }
        Task { [weak self] in
            try? await Task.sleep(until: ends, clock: .continuous)
            self?.apply()
        }
    }

    // MARK: - Actions - Keeping

    func join(_ pictures: BrowserTabPictures) {
        windows.add(pictures)
    }

    func save(_ picture: BrowserTabPicture, of tabID: UUID, from pictures: BrowserTabPictures) {
        guard allowedTabs?[tabID] != nil else { return }
        files.write(picture, of: tabID)
        for window in windows.allObjects where window !== pictures { window.adopt(picture, of: tabID) }
    }

    func picture(of tabID: UUID) async -> BrowserTabPicture? {
        guard allowedTabs?[tabID] != nil else { return nil }
        let picture = await files.read(tabID)
        return allowedTabs?[tabID] == nil ? nil : picture
    }

    /// Lets go of the pictures of the tabs that browse with `profileID`, as
    /// files and in every standard window's memory, once what sites kept there
    /// is cleared: those showing one of `hosts`, or all of them where it is nil.
    func forgetPictures(ofProfile profileID: UUID, on hosts: [String]?) {
        let spaces = browser.spaceModels.filter { $0.profileID == profileID }
        let cleared = spaces.flatMap(\.tabs.models).filter { tab in
            guard let hosts else { return true }
            guard let host = tab.url.flatMap(URL.init(string:))?.host() else { return false }
            return hosts.contains { BrowserWebsiteDataStore.matchesDataRecord(displayName: $0, host: host) }
        }
        // A closed tab's picture was about to go, so it goes whatever it shows.
        let closed = closings.filter { closing in spaces.contains { $0.id == closing.value.spaceID } }.keys
        for tabID in closed { closings[tabID] = nil }
        let tabIDs = Set(cleared.map(\.id)).union(closed)
        guard !tabIDs.isEmpty else { return }
        files.remove(tabIDs)
        for window in windows.allObjects { window.forget(tabIDs) }
    }
}

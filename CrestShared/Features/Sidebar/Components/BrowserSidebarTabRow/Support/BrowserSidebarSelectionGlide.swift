import SwiftUI

/// The selection of one Space's sidebar as it moves from the tab the window
/// showed to the one it shows now, between rows, pinned tiles, and each other.
///
/// At rest a row or a tile draws its own selection, so it scrolls and folds
/// with what holds it and nothing here costs anything. On the way, the
/// selection is one surface drawn behind every icon and title, which stay
/// where they are: `BrowserSidebarSelectionGlideSlice` draws it behind the
/// page, and again over each folder's and tile's own surface, which would
/// otherwise hide it. What it leaves and what it heads for hold their own
/// selection back until it lands.
@MainActor
@Observable
final class BrowserSidebarSelectionGlide {
    // MARK: - Types

    /// Where the selection lies and what it wears there.
    struct Pose: Equatable {
        /// In the window's global space.
        var frame: CGRect
        var cornerRadius: CGFloat
        var accent: Color
        var isPinned: Bool
    }

    /// A tab the selection leaves or heads for.
    struct Stop {
        let tabID: UUID
        let pose: Pose
    }

    /// What a pinned tile last drew with, and where. The tile's view owns it
    /// and writes to it unobserved.
    @MainActor
    final class Tile {
        var frame = CGRect.zero
        var accent: Color?
    }

    /// A move that waits for its surface to come on screen.
    private struct Departure {
        let source: Stop
        let destination: Stop
        let destinationDrawsItself: Bool
        let animation: Animation
    }

    /// What one tab draws in place of its own selection, observed on its own
    /// so a move redraws the two tabs it concerns.
    @MainActor
    @Observable
    fileprivate final class Hold {
        var look: BrowserSidebarRowLook?
    }

    /// A row's title changing ink as the selection covers or uncovers it.
    private struct InkChange {
        let time: TimeInterval
        let tabID: UUID
        let look: BrowserSidebarRowLook
    }

    // MARK: - Static Variables

    /// How much of a row the selection covers as its title changes ink.
    private static let inkCoverage: CGFloat = 0.5
    /// How finely the spring is read to find when that is.
    private static let inkStep: TimeInterval = 1 / 120
    /// How many tabs that are gone the glide keeps a hold for before it lets
    /// go of them.
    private static let staleHoldAllowance = 64

    // MARK: - Variables

    /// Where the moving selection lies, or nil at rest.
    private(set) var pose: Pose?
    /// Counts the moves that began from rest, so one that begins in the update
    /// that ended another still sets off.
    private(set) var departures = 0

    /// The scrolling list that holds the Space's rows.
    @ObservationIgnored let scrollRegionID = UUID()
    @ObservationIgnored private var holds: [UUID: Hold] = [:]
    @ObservationIgnored private var heldTabIDs: Set<UUID> = []
    /// The pinned tiles on screen, each there while its view is.
    @ObservationIgnored private var tiles: [UUID: Tile] = [:]
    @ObservationIgnored private var departure: Departure?
    @ObservationIgnored private var timeline: Task<Void, Never>?

    // MARK: - Actions - Reading

    /// What the tab draws while the selection is on its way from it or to it,
    /// or nil where it draws its own. Reading it observes that tab alone.
    func look(of tabID: UUID) -> BrowserSidebarRowLook? {
        if let hold = holds[tabID] { return hold.look }
        let hold = Hold()
        holds[tabID] = hold
        return hold.look
    }

    /// The pinned tile of `tabID` as the selection lies on it, or nil before
    /// the tile has been laid out.
    func tilePose(of tabID: UUID) -> Pose? {
        guard let tile = tiles[tabID], let accent = tile.accent, !tile.frame.isEmpty else { return nil }
        return Pose(
            frame: tile.frame, cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), accent: accent, isPinned: true)
    }

    // MARK: - Actions - Keeping

    func add(_ tile: Tile, of tabID: UUID) {
        tiles[tabID] = tile
    }

    /// Lets go of a tile whose view went away, unless another view of the tab
    /// has taken its place.
    func remove(_ tile: Tile, of tabID: UUID) {
        if tiles[tabID] === tile { tiles[tabID] = nil }
    }

    /// Lets go of the holds of tabs that are gone, once they outnumber the
    /// Space's `tabCount` by enough to be worth looking for.
    func forgetHolds(beyond tabCount: Int, keeping isShown: (UUID) -> Bool) {
        guard holds.count > tabCount + Self.staleHoldAllowance else { return }
        holds = holds.filter { heldTabIDs.contains($0.key) || isShown($0.key) }
    }

    // MARK: - Actions - Moving

    /// Takes the selection from `source` to `destination`, or on from wherever
    /// it is if it has yet to land.
    ///
    /// Where `destinationDrawsItself`, the destination shows its selection
    /// from the start and the moving one lands beneath it, as a row has to be
    /// whole for the page that zooms out of it.
    func move(from source: Stop, to destination: Stop, destinationDrawsItself: Bool, animation: Animation) {
        // A move that has yet to set off still lies where it was to leave.
        let source = departure?.source ?? source
        let isUnderWay = pose != nil && departure == nil
        guard isUnderWay || source.tabID != destination.tabID else { return land() }
        timeline?.cancel()
        departure = nil
        releaseHolds()
        if !destinationDrawsItself { hold(.resting, of: destination.tabID) }
        let inkedDestination = destinationDrawsItself ? nil : destination
        if isUnderWay {
            withAnimation(animation) { pose = destination.pose }
            run(Self.inkChanges(leaving: nil, reaching: inkedDestination, from: source.pose, to: destination.pose))
        } else {
            if !source.pose.isPinned { hold(.ink, of: source.tabID) }
            // The surface first shows where the selection was; `depart()`
            // sends it off once it does.
            departure = Departure(
                source: source, destination: destination, destinationDrawsItself: destinationDrawsItself,
                animation: animation)
            departures += 1
            pose = source.pose
        }
    }

    /// Sends the selection on its way, now that its surface is on screen. The
    /// titles it passes and its landing are timed from here.
    func depart() {
        guard let departure else { return }
        self.departure = nil
        let (source, destination) = (departure.source, departure.destination)
        withAnimation(departure.animation) { pose = destination.pose }
        run(
            Self.inkChanges(
                leaving: source, reaching: departure.destinationDrawsItself ? nil : destination,
                from: source.pose, to: destination.pose))
    }

    /// Ends the move at once: the tab the window shows draws its selection.
    func land() {
        guard pose != nil else { return }
        timeline?.cancel()
        timeline = nil
        departure = nil
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            releaseHolds()
            pose = nil
        }
    }

    /// Changes each title's ink as the selection passes it, then lands.
    private func run(_ changes: [InkChange]) {
        let start = ContinuousClock.now
        timeline = Task { [weak self] in
            do {
                for change in changes {
                    try await Self.wait(until: start + .seconds(change.time))
                    self?.hold(change.look, of: change.tabID)
                }
                try await Self.wait(until: start + .seconds(CrestMotion.selectionGlideSpring.settlingDuration))
                self?.land()
            } catch {
                // A later move, or a landing, took over.
            }
        }
    }

    /// Waits until `time`, and throws if the wait was canceled even as it
    /// ended, so a move that was replaced never touches the next one.
    private static func wait(until time: ContinuousClock.Instant) async throws {
        try await Task.sleep(until: time, clock: .continuous)
        try Task.checkCancellation()
    }

    // MARK: - Actions - Ink

    /// When the rows at either end change ink, in order. A tile shows an icon
    /// and no title, so it changes only as the selection lands.
    private static func inkChanges(
        leaving source: Stop?, reaching destination: Stop?, from start: Pose, to end: Pose
    ) -> [InkChange] {
        var changes: [InkChange] = []
        if let source, !source.pose.isPinned {
            let time = firstTime(from: start.frame, to: end.frame) {
                coverage(of: source.pose.frame, by: $0) < inkCoverage
            }
            changes.append(InkChange(time: time, tabID: source.tabID, look: .resting))
        }
        if let destination, !destination.pose.isPinned {
            let time = firstTime(from: start.frame, to: end.frame) {
                coverage(of: destination.pose.frame, by: $0) >= inkCoverage
            }
            changes.append(InkChange(time: time, tabID: destination.tabID, look: .ink))
        }
        return changes.sorted { $0.time < $1.time }
    }

    /// How far into the move from `start` to `end` the selection first lies
    /// where `condition` asks.
    private static func firstTime(
        from start: CGRect, to end: CGRect, until condition: (CGRect) -> Bool
    ) -> TimeInterval {
        let spring = CrestMotion.selectionGlideSpring
        let limit = spring.settlingDuration
        return stride(from: 0, to: limit, by: inkStep).first { time in
            let progress = CGFloat(spring.value(target: 1.0, time: time))
            return condition(
                CGRect(
                    x: start.minX + (end.minX - start.minX) * progress,
                    y: start.minY + (end.minY - start.minY) * progress,
                    width: start.width + (end.width - start.width) * progress,
                    height: start.height + (end.height - start.height) * progress))
        } ?? limit
    }

    private static func coverage(of row: CGRect, by selection: CGRect) -> CGFloat {
        let shared = row.intersection(selection)
        guard !shared.isNull, !row.isEmpty else { return 0 }
        return (shared.width * shared.height) / (row.width * row.height)
    }

    // MARK: - Mutators

    private func hold(_ look: BrowserSidebarRowLook, of tabID: UUID) {
        let hold = holds[tabID] ?? Hold()
        holds[tabID] = hold
        heldTabIDs.insert(tabID)
        if hold.look != look { hold.look = look }
    }

    private func releaseHolds() {
        for tabID in heldTabIDs { holds[tabID]?.look = nil }
        heldTabIDs = []
    }
}

extension EnvironmentValues {
    /// The glide that moves a Space's selection between its rows and tiles,
    /// or nil where the selection changes in place or the list moves it.
    @Entry var browserSidebarSelectionGlide: BrowserSidebarSelectionGlide? = nil
}

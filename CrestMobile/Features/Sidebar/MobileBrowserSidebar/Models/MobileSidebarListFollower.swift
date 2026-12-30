import SwiftUI

/// Keeps one Space's tab list with the tab its window shows.
///
/// The list opens with that tab in the middle: as it first appears, comes back
/// from a page or shows its Space. While the person sees the list, another
/// shown tab, or one that opens, moves it no further than its row needs, and a
/// row whole in view never moves it. Where the person scrolls the list, it
/// stays.
///
/// Each of these asks for one row. The list is scrolled on a main actor turn of
/// its own, a look at a time, never from inside a scroll or geometry callback:
/// those only wake the follower, as a scroll made inside one can keep SwiftUI
/// laying the list out for ever.
@MainActor
@Observable
final class MobileSidebarListFollower {
    // MARK: - Types

    /// A row the list is bringing to its place.
    private final class Ask {
        // MARK: - Variables

        let tabID: UUID
        let placement: MobileSidebarRowPlacement
        let isAnimated: Bool
        /// Whether the list opens with the row, and shows nothing of the way
        /// there.
        let opensList: Bool
        /// Whether every row is on its way to another place, over as many
        /// frames as the list takes for it. The row then keeps to its own
        /// until the list has come to rest.
        var holdsUntilRest = false
        /// Where the list was as it set out, from which its way is measured.
        var start: CGFloat?
        /// Where the list was last sent.
        var destination: CGFloat?
        var looks = 0
        var looksSinceScroll = 0
        /// The looks since the list or its content last changed its size.
        var looksAtRest = 0
        var scrolls = 0

        // MARK: - Initializers

        init(tabID: UUID, placement: MobileSidebarRowPlacement, isAnimated: Bool, opensList: Bool) {
            self.tabID = tabID
            self.placement = placement
            self.isAnimated = isAnimated
            self.opensList = opensList
        }
    }

    /// What a list that another took the place of last told of itself.
    private struct Replaced {
        // MARK: - Variables

        let listID: UUID
        var metrics: MobileSidebarListState.Metrics
        var frame: CGRect
        var scene: MobileSidebarListState.Scene?
    }

    /// Where an ask takes the list.
    private struct Aim {
        let offset: CGFloat
        /// Whether the row itself says so, rather than where it should be.
        let isExact: Bool
    }

    // MARK: - Static Variables

    /// The time between two looks at the list, about a frame.
    private static let lookInterval = Duration.milliseconds(16)
    /// How many looks a row that was just added, or a scroll, has to show in
    /// the list before the follower goes by what it knows of the rows.
    private static let patience = 3
    /// The most looks and scrolls one ask takes, after which the list stays
    /// where it is.
    private static let lookLimit = 120
    /// An ask that holds until the list rests goes by the looks alone.
    private static let scrollLimit = 6
    /// How near its place counts as there.
    private static let tolerance: CGFloat = 0.5
    /// SwiftUI takes a scroll to the place it last sent the list to for none
    /// at all, so one that has to be made again goes this much beside it.
    private static let nudge: CGFloat = 0.01
    /// How long a list that leaves the screen stays as it was, through the
    /// motion that takes it away and for a person who comes straight back.
    private static let leaveDelay = Duration.milliseconds(600)
    /// How long an open row menu holds the list still. A menu whose end was
    /// never told must not hold it for good.
    private static let menuLimit = Duration.seconds(5)

    // MARK: - Variables

    /// Where the list scrolls to, for its scroll view.
    var position = ScrollPosition()
    @ObservationIgnored let glide: BrowserSidebarSelectionGlide
    @ObservationIgnored let selection: MobileSidebarListSelection
    @ObservationIgnored private let list: MobileSidebarListState
    /// The list on screen. One that takes its place, as in another layout of
    /// the window, appears before it goes.
    @ObservationIgnored private var listID: UUID?
    /// The lists others took the place of, the last to tell of itself at the
    /// end. For as long as they take to go they still tell, and keep rows where
    /// the new list has none yet. One that has yet to go can also come back,
    /// which it never tells.
    @ObservationIgnored private var replacedLists: [Replaced] = []
    /// The lists that appeared and are not gone, which alone can come back.
    @ObservationIgnored private var openLists: Set<UUID> = []
    @ObservationIgnored private var ask: Ask?
    /// Whether the person holds the list or has it coasting.
    @ObservationIgnored private var isHeld = false
    /// The looks to take though nothing is asked for, for rows that are laid
    /// out after the change that moved them.
    @ObservationIgnored private var restLooks = 0
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var menuWait: Task<Void, Never>?

    // MARK: - Initializers

    init() {
        let glide = BrowserSidebarSelectionGlide()
        let list = MobileSidebarListState(scrollRegionID: glide.scrollRegionID)
        self.glide = glide
        self.list = list
        selection = MobileSidebarListSelection(of: list, glide: glide)
    }

    // MARK: - Actions - Opening

    /// The list `listID` of `space` appears, with the shown tab in the middle.
    func open(
        _ space: SpaceModel, in interaction: BrowserSidebarInteractionState,
        capabilities: BrowserInteractionCapabilities, scene: MobileSidebarListState.Scene, as listID: UUID
    ) {
        openLists.insert(listID)
        takeOver(with: listID)
        list.list(space, in: interaction, capabilities: capabilities)
        list.scene = scene
        openAtShownTab(.middle)
        if !replacedLists.isEmpty { ask?.holdsUntilRest = true }
        takeRevealRequest()
        wake()
    }

    /// The list `listID` is gone, and everything under way with it, unless
    /// another has taken its place.
    func close(_ listID: UUID) {
        openLists.remove(listID)
        guard self.listID == listID else {
            // The rows are the new list's own from here on.
            if forgetReplaced(listID) != nil { wake() }
            return
        }
        self.listID = nil
        replacedLists.removeAll { !openLists.contains($0.listID) }
        if let returned = replacedLists.popLast() { return bringBack(returned) }
        list.interaction?.sidebarReorderState.geometry.removeScrollRegion(for: glide.scrollRegionID)
        ask = nil
        isHeld = false
        list.isScrolling = false
        for task in [settling, leaving, menuWait] { task?.cancel() }
        settling = nil
        leaving = nil
        menuWait = nil
        selection.reset()
    }

    /// The list on screen went, and one it had taken the place of is the list
    /// again, as in a window that folds back before that one was gone.
    private func bringBack(_ returned: Replaced) {
        guard let interaction = list.interaction else { return }
        listID = returned.listID
        list.scene = returned.scene
        ask = nil
        isHeld = false
        list.isScrolling = false
        _ = list.measure(returned.metrics, for: interaction.sidebarReorderState)
        list.measure(regionFrame: returned.frame, for: interaction.sidebarReorderState)
        openAtShownTab(.middle)
        ask?.holdsUntilRest = true
        wake()
    }

    /// Whether what the list `listID` tells of itself counts. A list that takes
    /// another's place can tell before it appears, and the one it replaces
    /// still tells as it goes, which `note` keeps.
    private func follows(_ listID: UUID, note: (inout Replaced) -> Void = { _ in }) -> Bool {
        guard self.listID != listID else { return true }
        if var replaced = forgetReplaced(listID) {
            note(&replaced)
            replacedLists.append(replaced)
            return false
        }
        takeOver(with: listID)
        return true
    }

    private func takeOver(with listID: UUID) {
        guard self.listID != listID else { return }
        forgetReplaced(listID)
        if let replaced = self.listID {
            replacedLists.append(
                Replaced(listID: replaced, metrics: list.metrics, frame: list.regionFrame, scene: list.scene))
        }
        self.listID = listID
    }

    @discardableResult
    private func forgetReplaced(_ listID: UUID) -> Replaced? {
        replacedLists.firstIndex { $0.listID == listID }.map { replacedLists.remove(at: $0) }
    }

    /// Opens the list anew at the shown tab, but for a lift in flight, whose
    /// rows must stay under the finger.
    private func openAtShownTab(_ placement: MobileSidebarRowPlacement) {
        guard !list.hasLiftInFlight else { return }
        bringShownTab(to: placement, isAnimated: false, opensList: true)
    }

    // MARK: - Actions - Following

    /// Takes what the list `listID` and its window show now.
    func sceneDidChange(to scene: MobileSidebarListState.Scene, as listID: UUID) {
        guard follows(listID, note: { $0.scene = scene }) else { return }
        let previous = list.scene
        list.scene = scene
        let isAnotherTab = previous?.shownTabID != scene.shownTabID
        let gainedRow = scene.shownTabHasRow && previous?.shownTabHasRow == false
        let isRearranged = previous.map(scene.rearranges) ?? false
        // What was asked for the tab shown before, or for a row that is gone,
        // no longer counts.
        if isAnotherTab || !scene.shownTabHasRow, ask?.tabID == previous?.shownTabID { ask = nil }
        let wasShown = previous?.isShown == true
        if scene.isShown, !wasShown {
            comeBack(isAnotherTab: isAnotherTab)
        } else if !scene.isShown, wasShown {
            leave()
        } else if isRearranged {
            // Every open tab has another place now, so where the list stood
            // says nothing.
            openAtShownTab(.middle)
        } else if isAnotherTab || gainedRow {
            shownTabDidChange(isAnotherTab: isAnotherTab)
        }
        if isRearranged { ask?.holdsUntilRest = true }
        takeRevealRequest()
        // The next tab's row draws its selection in this same update, and the
        // pill of the one before must not outlast it.
        if isAnotherTab, ask?.opensList != true { selection.refresh() }
        wake()
    }

    /// The person sees the list again.
    private func comeBack(isAnotherTab: Bool) {
        // An open menu would have covered whatever brought the list back.
        list.interaction?.forgetRowMenu()
        guard let leaving else { return openAtShownTab(.middle) }
        // The list has not left yet, and is as the person saw it last.
        leaving.cancel()
        self.leaving = nil
        if isAnotherTab { openAtShownTab(.middleUnlessSeen) }
    }

    /// The person no longer sees the list, or its Space slides away. It moves
    /// to the shown tab once it is out of sight. A page that zooms out of its
    /// row, and back into it, needs the row there, and still as the page
    /// leaves.
    private func leave() {
        // Nothing asked for as the person tapped a row moves it under its page.
        ask = nil
        // A list that goes as it coasts may never tell that it came to rest.
        isHeld = false
        list.isScrolling = false
        if list.liesUnderPage { openAtShownTab(.middleUnlessSeen) }
        leaving = Task { [weak self] in
            do { try await Task.sleep(for: Self.leaveDelay) } catch { return }
            self?.hasLeft()
        }
    }

    private func hasLeft() {
        leaving = nil
        openAtShownTab(.middle)
        wake()
    }

    /// The window shows another tab in the Space, or the shown one now has a
    /// row: a Start Page took an address, or a pinned tab was unpinned.
    private func shownTabDidChange(isAnotherTab: Bool) {
        guard list.scene?.isShown == true else {
            guard leaving != nil else { return openAtShownTab(.middle) }
            if list.liesUnderPage { openAtShownTab(.middleUnlessSeen) }
            return
        }
        bringShownTab(to: isAnotherTab ? .nearest : .nearestWithRoom)
    }

    /// Takes the tab the window opened or stepped to, if this is the list the
    /// person sees it in. A list under a page leaves it for the one over it.
    private func takeRevealRequest() {
        guard let scene = list.scene, scene.isShown, let request = scene.revealRequest,
            request.spaceID == list.space?.id, list.interaction?.revealRequest == request
        else { return }
        list.interaction?.revealRequest = nil
        guard !request.isStale else { return }
        if request.tabID == scene.shownTabID {
            bringShownTab(to: request.followsSelection ? .nearest : .nearestWithRoom)
        } else if !request.followsSelection, ask == nil || ask?.tabID != scene.shownTabID, !isHeld,
            !scene.isWorkedIn
        {
            // A tab that opened in the background never takes the list from
            // the shown one, nor moves it under a finger.
            bring(request.tabID, to: .nearestWithRoom)
        }
    }

    // MARK: - Actions - Scrolling

    /// The list scrolled, or its content or its size changed: the rows' origin
    /// goes out first, then the selection on its way follows its row, and then
    /// this follows both.
    func listDidScroll(
        to metrics: MobileSidebarListState.Metrics, in interaction: BrowserSidebarInteractionState, as listID: UUID
    ) {
        guard follows(listID, note: { $0.metrics = metrics }) else { return }
        let resized =
            metrics.contentHeight != list.metrics.contentHeight
            || metrics.viewportHeight != list.metrics.viewportHeight
        let distance = list.measure(metrics, for: interaction.sidebarReorderState)
        if distance != .zero { glide.listDidScroll(by: distance) }
        listDidMove(resized: resized)
    }

    /// The list moved in the window, or took another size there.
    func listDidMove(to frame: CGRect, in interaction: BrowserSidebarInteractionState, as listID: UUID) {
        guard follows(listID, note: { $0.frame = frame }) else { return }
        let resized = frame.size != list.regionFrame.size
        list.measure(regionFrame: frame, for: interaction.sidebarReorderState)
        listDidMove(resized: resized)
    }

    private func listDidMove(resized: Bool) {
        if ask?.opensList != true { selection.refresh(afterScroll: !resized) }
        if resized || ask != nil { wake() }
    }

    func phaseDidChange(to phase: ScrollPhase, as listID: UUID) {
        guard follows(listID) else { return }
        list.isScrolling = phase.isScrolling
        isHeld = phase.isScrolling && phase != .animating
        // The list is the person's from the first touch that scrolls it.
        if phase == .interacting { ask = nil }
        if phase == .tracking { list.interaction?.forgetRowMenu() }
        if phase == .idle { wake() }
    }

    // MARK: - Actions - Asking

    /// The person pressed the pill, which brings the shown tab's row to the
    /// middle of the list. With the finger on the pill the list at most coasts,
    /// and the press takes it over.
    func pillWasPressed() {
        list.interaction?.forgetRowMenu()
        isHeld = false
        guard let tabID = list.scene?.shownTabID else { return }
        request(tabID, to: .middle, isAnimated: true, opensList: false)
    }

    private func bringShownTab(
        to placement: MobileSidebarRowPlacement, isAnimated: Bool = true, opensList: Bool = false
    ) {
        guard let scene = list.scene, scene.shownTabHasRow, let tabID = scene.shownTabID else { return }
        bring(tabID, to: placement, isAnimated: isAnimated, opensList: opensList)
    }

    /// Asks for the row of `tabID`, unless its section is closed over it or it
    /// has none.
    private func bring(
        _ tabID: UUID, to placement: MobileSidebarRowPlacement, isAnimated: Bool = true, opensList: Bool = false
    ) {
        guard let tab = list.space?.shownTab(tabID), MobileSidebarListState.hasRow(tab), !list.isClosedAway(tab)
        else { return }
        if let ask, ask.tabID == tabID, !placement.takesPrecedence(over: ask.placement) { return }
        request(tabID, to: placement, isAnimated: isAnimated, opensList: opensList)
    }

    private func request(
        _ tabID: UUID, to placement: MobileSidebarRowPlacement, isAnimated: Bool, opensList: Bool
    ) {
        ask = Ask(tabID: tabID, placement: placement, isAnimated: isAnimated, opensList: opensList)
        if opensList { selection.reset() }
        wake()
    }

    // MARK: - Actions - Settling

    /// Has the follower look at the list, starting with the next turn.
    private func wake() {
        restLooks = Self.patience
        guard settling == nil else { return }
        settling = Task { [weak self] in
            while !Task.isCancelled, self?.settle() == true {
                do { try await Task.sleep(for: Self.lookInterval) } catch { return }
            }
        }
    }

    /// Looks at the list once: takes the row that was asked for a step nearer
    /// to its place, and puts the selection where the rows are now. Returns
    /// whether to look again.
    private func settle() -> Bool {
        list.noteLook()
        let isOnItsWay = bringAskedRow()
        restLooks -= 1
        if ask?.opensList != true {
            selection.refresh(rowsAreLaidOut: !isOnItsWay && restLooks <= 0 && !list.isScrolling)
        }
        if isOnItsWay || restLooks > 0 { return true }
        settling = nil
        return false
    }

    /// Returns whether the row asked for is still on its way. An ask that has
    /// to wait for the person or for the list's frame is woken as that ends.
    private func bringAskedRow() -> Bool {
        guard let ask, list.isMeasured, canScroll(for: ask) else { return false }
        ask.looks += 1
        let start = ask.start ?? list.metrics.offset
        ask.start = start
        guard ask.looks <= Self.lookLimit, let tab = list.space?.shownTab(ask.tabID) else {
            self.ask = nil
            return false
        }
        ask.looksSinceScroll += 1
        let isAtRest = list.isStill && list.keepsSize && replacedLists.isEmpty
        ask.looksAtRest = isAtRest ? ask.looksAtRest + 1 : 0
        // Content that is still growing cannot tell yet how far it scrolls.
        guard list.isStill, let aim = aim(for: tab, asked: ask, from: start) else { return true }
        guard abs(aim.offset - list.metrics.offset) > Self.tolerance else {
            guard !aim.isExact else {
                guard !ask.holdsUntilRest || ask.looksAtRest > Self.patience else { return true }
                self.ask = nil
                return false
            }
            if ask.looksSinceScroll > Self.patience {
                // The row is not where it was thought to be. The rows laid out
                // here tell better.
                list.forgetPlace(of: tab)
                ask.looksSinceScroll = 0
            }
            return true
        }
        let isUnderWay =
            ask.destination.map { abs($0 - aim.offset) <= Self.tolerance } == true
            && (list.isScrolling || ask.looksSinceScroll <= Self.patience)
        guard !isUnderWay else { return true }
        guard ask.holdsUntilRest || ask.scrolls < Self.scrollLimit else {
            self.ask = nil
            return false
        }
        ask.scrolls += 1
        ask.looksSinceScroll = 0
        ask.destination = aim.offset
        scroll(to: aim.offset, isAnimated: ask.isAnimated)
        return true
    }

    /// Whether the list may move for `ask` now: not in the person's hands, nor
    /// while they work in it. An open menu gives way after a while.
    private func canScroll(for ask: Ask) -> Bool {
        if ask.opensList { return !list.hasLiftInFlight }
        guard isHeld || list.scene?.isWorkedIn == true else { return true }
        if list.interaction?.isRowMenuOpen == true, menuWait == nil {
            menuWait = Task { [weak self] in
                do { try await Task.sleep(for: Self.menuLimit) } catch { return }
                self?.menuWaitDidEnd(for: ask)
            }
        }
        return false
    }

    private func menuWaitDidEnd(for waiting: Ask) {
        menuWait = nil
        guard ask === waiting else { return wake() }
        list.interaction?.forgetRowMenu()
        wake()
    }

    /// Where `ask` takes the list for `tab`, measured from where it set out,
    /// or nil while the row has yet to be laid out.
    private func aim(for tab: TabStateModel, asked ask: Ask, from start: CGFloat) -> Aim? {
        let moved = list.metrics.offset - start
        func distance(to row: CGRect, for placement: MobileSidebarRowPlacement) -> CGFloat {
            placement.distance(list.reach(of: tab, at: row), list.size.height, list.metrics.underlap)
        }
        func offset(past distance: CGFloat) -> CGFloat {
            min(max(0, start + distance), list.metrics.maximumOffset)
        }
        if let row = list.row(of: tab)?.offsetBy(dx: 0, dy: moved) {
            return Aim(offset: offset(past: distance(to: row, for: ask.placement)), isExact: true)
        }
        guard ask.opensList || ask.looks > Self.patience,
            let row = list.awayRow(of: tab)?.offsetBy(dx: 0, dy: moved)
        else { return nil }
        // Going to the middle of about where it is lays the row out, whatever
        // the place it is for.
        let isAway = distance(to: row, for: ask.placement) != 0
        return Aim(offset: offset(past: isAway ? distance(to: row, for: .middle) : 0), isExact: false)
    }

    private func scroll(to offset: CGFloat, isAnimated: Bool) {
        let nudged = offset + (offset > 0 ? -Self.nudge : Self.nudge)
        let target = position.y == offset ? nudged : offset
        var transaction = Transaction(animation: animation(where: isAnimated))
        transaction.disablesAnimations = transaction.animation == nil
        withTransaction(transaction) { position.scrollTo(y: target) }
    }

    private func animation(where isAnimated: Bool) -> Animation? {
        isAnimated ? CrestMotion.selectionGlide.unlessReducingMotion(list.scene?.reducesMotion == true) : nil
    }
}

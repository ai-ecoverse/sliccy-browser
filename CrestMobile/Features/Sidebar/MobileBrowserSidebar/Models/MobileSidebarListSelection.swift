import SwiftUI

/// The selection of one Space's list where the shown tab's row leaves view: it
/// gathers into a pill at the edge the row left by, and spreads over the row
/// again as that comes back.
///
/// While the row is whole in view it draws the selection itself, and nothing
/// here costs anything. From the moment any of it is out of view the selection
/// has a `seat`: `MobileSidebarSelectedTabPill` draws it, with a picture of the
/// row, and the row stays empty. While the selection glides from tab to tab
/// the glide draws it instead, and heads for the seat.
///
/// A tab that stands as a card keeps its ring, which never gathers or travels:
/// the pill stands at the edge once none of the card is in view, and not
/// before.
@MainActor
@Observable
final class MobileSidebarListSelection {
    // MARK: - Types

    /// Where the selection of one tab lies over the list.
    struct Seat: Equatable {
        /// How the tab's row is drawn, for the picture the selection carries.
        let row: MobileSidebarSelectedRow
        /// The edge the row lies past, or the nearer one.
        let edge: VerticalEdge
        var pose: SidebarListSelectorPose
        /// The selection over the whole row, wherever that lies.
        let rest: SidebarListSelectorPose
        /// Whether the tab stands as a card, which nothing gathers out of: the
        /// pill comes and goes in place.
        var standsForCard = false

        /// Whether any of the selection has left its row for the edge.
        var hasGathered: Bool { pose.collapse > 0 }
    }

    // MARK: - Static Variables

    /// The most of a row that is out of view for a glide to still take it for
    /// shown, in a list whose selection does not gather.
    private static let mostOutOfView: CGFloat = 0.5

    // MARK: - Variables

    /// Where the selection lies while its row is not whole in view, or nil
    /// while the row draws it.
    private(set) var seat: Seat?
    /// How far the list has scrolled the row since the selection set out for
    /// it, which lies on top of the seat's pose so that a scroll never touches
    /// its spring.
    private(set) var shift: CGFloat = 0
    /// Counts the times the selection set out from its row, once the pill is
    /// there to show it.
    private(set) var departures = 0

    @ObservationIgnored let glide: BrowserSidebarSelectionGlide
    @ObservationIgnored private let list: MobileSidebarListState
    /// The tab whose selection this is.
    @ObservationIgnored private var tabID: UUID?
    /// Where the selection of the tab shown before lay, for the glide that
    /// leaves it.
    @ObservationIgnored private var leftSeat: Seat?
    /// Where the selection goes once the pill shows it over its row.
    @ObservationIgnored private var destination: Seat?
    /// How the shown tab's row is drawn, and how wide it was then.
    @ObservationIgnored private var drawnRow: (row: MobileSidebarSelectedRow, width: CGFloat)?
    /// When the selection arrives, while it is on its way along its spring.
    @ObservationIgnored private var arrivesAt: ContinuousClock.Instant?
    @ObservationIgnored private var arrival: Task<Void, Never>?

    /// The pill as the sidebar's density draws it.
    var pill: SidebarListSelectorPose.Pill {
        SidebarListSelectorPose.Pill(
            iconSize: TabFaviconMetrics.defaultSize * CGFloat(BrowserSidebarDensity.current.contentScale))
    }

    // MARK: - Initializers

    init(of list: MobileSidebarListState, glide: BrowserSidebarSelectionGlide) {
        self.list = list
        self.glide = glide
    }

    // MARK: - Actions - Following

    /// Puts the selection where the list has the shown tab's row now. Only a
    /// scroll leaves how the row is drawn as it was. Once a list at rest had
    /// the time to lay its rows out, one still missing is out of view.
    func refresh(afterScroll: Bool = false, rowsAreLaidOut: Bool = false) {
        if !afterScroll { drawnRow = nil }
        let tab = list.scene?.shownTabID.flatMap { list.space?.shownTab($0) }
        let isAnotherTab = tab?.id != tabID
        if isAnotherTab {
            leftSeat = drawnSeat
            tabID = tab?.id
        }
        if let tab, list.showsAsCard(tab) {
            seatCard(of: tab, isAnotherTab: isAnotherTab, rowsAreLaidOut: rowsAreLaidOut)
            return
        }
        guard let tab, !list.isLifted(tab), let next = seat(of: tab, rowsAreLaidOut: rowsAreLaidOut) else {
            // Until the list tells where the row went, a pill stays.
            let awaitsRow = !isAnotherTab && gathersOutOfView && list.scene?.shownTabHasRow == true
            if !awaitsRow || tab.map(list.isLifted) == true { put(nil) }
            return
        }
        if glide.pose != nil {
            put(next)
            glide.turn(to: stop(at: next))
        } else if isAnotherTab || !travels(to: next) {
            put(next)
        } else {
            travel(to: next)
        }
    }

    /// Leaves everything to the list's rows, as while the list opens and once
    /// it is gone.
    func reset() {
        tabID = nil
        leftSeat = nil
        drawnRow = nil
        put(nil)
    }

    // MARK: - Actions - Gliding

    /// Where a glide that leaves `tab` sets out, or nil where nothing tells or
    /// the tab stands as a card. The list may have taken up the next tab
    /// already.
    func stop(leaving tab: TabStateModel) -> BrowserSidebarSelectionGlide.Stop? {
        guard !list.showsAsCard(tab) else { return nil }
        let drawn = [drawnSeat, leftSeat].compactMap { $0 }.first { $0.row.tabID == tab.id }
        return (drawn ?? seat(of: tab)).map(stop)
    }

    /// Where a glide to `tab` ends, or nil where nothing tells or the tab
    /// stands as a card: over its row, or at the edge the row lies past.
    func stop(reaching tab: TabStateModel) -> BrowserSidebarSelectionGlide.Stop? {
        list.showsAsCard(tab) ? nil : seat(of: tab).map(stop)
    }

    private func stop(at seat: Seat) -> BrowserSidebarSelectionGlide.Stop {
        let origin = list.regionFrame.origin
        return BrowserSidebarSelectionGlide.Stop(
            tabID: seat.row.tabID,
            pose: BrowserSidebarSelectionGlide.Pose(
                frame: seat.pose.frame.offsetBy(dx: origin.x, dy: origin.y), cornerRadius: seat.pose.cornerRadius,
                accent: list.scene?.accent ?? .accentColor, isPinned: false, collapse: seat.pose.collapse))
    }

    // MARK: - Actions - Seating

    /// Whether the selection gathers at the edge as its row leaves view. The
    /// row a page zooms out of stays whole under it.
    private var gathersOutOfView: Bool { !list.liesUnderPage }

    /// The seat as it is drawn now, wherever the list has scrolled its row.
    private var drawnSeat: Seat? {
        var drawn = seat
        drawn?.pose.frame.origin.y += shift
        return drawn
    }

    /// Where the selection of `tab` belongs now, or nil where the list has no
    /// row of it, or cannot tell yet where that is.
    private func seat(of tab: TabStateModel, rowsAreLaidOut: Bool = false) -> Seat? {
        guard list.isMeasured, MobileSidebarListState.hasRow(tab) else { return nil }
        let isClosedAway = list.isClosedAway(tab)
        if !isClosedAway, let frame = list.row(of: tab) {
            list.remember(frame, of: tab)
            return seat(of: tab, over: frame)
        }
        guard gathersOutOfView else { return nil }
        if let frame = list.awayRow(of: tab) {
            // The saved tabs close over their rows just above the list. Any
            // other row that seems to be in view may only just be coming.
            guard let edge = isClosedAway ? .top : edge(past: frame, rowsAreLaidOut: rowsAreLaidOut) else {
                return nil
            }
            return seat(of: tab, over: frame, goneBy: edge)
        }
        guard isClosedAway else { return nil }
        let height = CrestLayout.minimumHitTarget
        return seat(of: tab, over: CGRect(x: 0, y: -height, width: list.size.width, height: height), goneBy: .top)
    }

    /// Puts the pill at the edge past which the card of `tab` lies, or puts
    /// it away while any of the card is in view. Until the list tells where
    /// the card is, a pill stays.
    private func seatCard(of tab: TabStateModel, isAnotherTab: Bool, rowsAreLaidOut: Bool) {
        guard list.isMeasured, gathersOutOfView, MobileSidebarListState.hasRow(tab), !list.isLifted(tab) else {
            return putCardPill(nil)
        }
        let edge: VerticalEdge?
        if let card = list.row(of: tab) {
            list.remember(card, of: tab)
            edge = self.edge(past: card, rowsAreLaidOut: false)
            if edge == nil { return putCardPill(nil) }
        } else {
            edge = list.awayRow(of: tab).flatMap { self.edge(past: $0, rowsAreLaidOut: rowsAreLaidOut) }
        }
        guard let edge else {
            if isAnotherTab { putCardPill(nil) }
            return
        }
        // The pill is a row's: it stands where a row would that just left.
        let height = CrestLayout.minimumHitTarget
        let row = CGRect(
            x: 0, y: edge == .top ? -height : list.size.height, width: list.size.width, height: height)
        var next = seat(of: tab, over: row, goneBy: edge)
        next?.standsForCard = true
        putCardPill(next)
    }

    /// Shows the pill of a card, or puts it away, fading in place.
    private func putCardPill(_ next: Seat?) {
        guard (seat == nil) != (next == nil), list.scene?.reducesMotion == false else { return put(next) }
        put(seat)
        withAnimation(CrestMotion.selection) { seat = next }
        glide.carry(next?.row.tabID)
    }

    private func seat(of tab: TabStateModel, over frame: CGRect) -> Seat? {
        guard let row = row(of: tab, width: frame.width), let scene = list.scene else { return nil }
        let size = list.size
        let rest = row.restingPose(over: frame)
        let edge = SidebarListSelectorPose.edge(ofRow: rest.frame, in: size)
        guard gathersOutOfView else {
            let share = SidebarListSelectorPose.shareOutOfView(ofRow: rest.frame, in: size)
            return share < Self.mostOutOfView ? Seat(row: row, edge: edge, pose: rest, rest: rest) : nil
        }
        var collapse = SidebarListSelectorPose.collapse(
            ofRow: rest.frame, in: size, reducesMotion: scene.reducesMotion)
        // The row keeps the field its name is being edited in, and goes where
        // a lift among the rows moves it.
        if collapse < 1, list.interaction?.isNamingRow == true || list.hasLiftInFlight { collapse = 0 }
        return Seat(
            row: row, edge: edge, pose: rest.gathered(by: collapse, at: edge, of: size, into: pill), rest: rest)
    }

    private func seat(of tab: TabStateModel, over frame: CGRect, goneBy edge: VerticalEdge) -> Seat? {
        guard let row = row(of: tab, width: frame.width) else { return nil }
        let rest = row.restingPose(over: frame)
        return Seat(row: row, edge: edge, pose: rest.gathered(by: 1, at: edge, of: list.size, into: pill), rest: rest)
    }

    /// The edge the row that is about at `frame` lies past, or nil while it may
    /// still be laid out in view.
    private func edge(past frame: CGRect, rowsAreLaidOut: Bool) -> VerticalEdge? {
        guard rowsAreLaidOut || frame.maxY <= 0 || frame.minY >= list.size.height else { return nil }
        return frame.midY < list.size.height / 2 ? .top : .bottom
    }

    /// How the list draws the row of `tab`, `width` wide, kept for the shown
    /// tab through a scroll.
    private func row(of tab: TabStateModel, width: CGFloat) -> MobileSidebarSelectedRow? {
        if let drawnRow, drawnRow.row.tabID == tab.id, drawnRow.width == width { return drawnRow.row }
        guard let space = list.space else { return nil }
        let row = MobileSidebarSelectedRow(
            of: tab, in: space, width: width, sharesOneRow: list.sharesOneRow(tab, width: width),
            iconSize: pill.iconSize, capabilities: list.capabilities)
        if tab.id == tabID { drawnRow = (row, width) }
        return row
    }

    /// Puts the selection at `next` at once, or gives it back to the row where
    /// none of it has gathered.
    private func put(_ next: Seat?) {
        arrival?.cancel()
        arrival = nil
        arrivesAt = nil
        destination = nil
        let shown = next?.hasGathered == true ? next : nil
        if seat != shown || shift != 0 {
            changeAtOnce {
                seat = shown
                shift = 0
            }
        }
        glide.carry(shown?.row.tabID)
    }

    // MARK: - Actions - Traveling

    /// Whether the selection goes to `next` along its spring: while it is on
    /// its way, and where one scroll takes it further than it can follow
    /// without a jump.
    private func travels(to next: Seat) -> Bool {
        guard list.scene?.reducesMotion == false, BrowserDeviceAppearanceStore.shared.animatesTabSelection else {
            return false
        }
        if arrivesAt != nil || destination != nil { return true }
        if let seat, seat.edge != next.edge, seat.hasGathered, next.hasGathered { return true }
        return abs(next.pose.collapse - (seat?.pose.collapse ?? 0)) > SidebarListSelectorPose.followedCollapse
    }

    private func travel(to next: Seat) {
        if destination != nil {
            destination = next
            return
        }
        guard let seat else {
            // The pill first shows the selection over its row, or just past
            // the edge where the row is long gone; `depart()` sends it off
            // once it does.
            var start = next.rest
            start.frame.origin.y = min(max(start.frame.minY, -start.frame.height), list.size.height)
            destination = next
            changeAtOnce { self.seat = Seat(row: next.row, edge: next.edge, pose: start, rest: next.rest) }
            departures += 1
            glide.carry(next.row.tabID)
            return
        }
        if arrivesAt != nil, !seat.hasGathered, !next.hasGathered {
            // The row scrolls on as the selection spreads over it.
            let scrolled = next.pose.frame.minY - seat.pose.frame.minY
            if scrolled != shift { changeAtOnce { shift = scrolled } }
            return
        }
        head(for: next)
    }

    /// Sends the selection from its row to the edge, now that the pill shows
    /// it.
    func depart() {
        guard let destination else { return }
        self.destination = nil
        if destination.hasGathered { head(for: destination) } else { put(nil) }
    }

    private func head(for next: Seat) {
        var target = next
        target.pose.frame.origin.y -= shift
        guard target.pose != seat?.pose || target.edge != seat?.edge else { return }
        withAnimation(CrestMotion.selectionGlide) { seat = target }
        glide.carry(target.row.tabID)
        arrivesAt = .now + .seconds(CrestMotion.selectionGlideSpring.settlingDuration)
        guard arrival == nil else { return }
        arrival = Task { [weak self] in
            do {
                while let arrivesAt = self?.arrivesAt, ContinuousClock.now < arrivesAt {
                    try await Task.sleep(until: arrivesAt, clock: .continuous)
                }
                try Task.checkCancellation()
                self?.arrive()
            } catch {
                // The selection was put somewhere else meanwhile.
            }
        }
    }

    /// The selection has come to where it was headed, and rests there or on
    /// its row.
    private func arrive() {
        put(drawnSeat)
    }

    /// Makes `change` with no animation of its own or of the views it reaches.
    private func changeAtOnce(_ change: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

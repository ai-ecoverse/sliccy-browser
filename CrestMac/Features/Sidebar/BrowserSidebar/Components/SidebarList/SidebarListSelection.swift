import AppKit
import SwiftUI

/// The selection in the native sidebar list: one surface that is always
/// somewhere in view. It lies on the row of the tab the window shows,
/// wherever that row is, inside a folder or a split as well; moves to the
/// next row the window shows; and gathers into the pill at the list's edge
/// as its row leaves view, and spreads over the row again as it returns. It
/// moves the same way to a pinned tile above the list. Only the highlight
/// travels between tabs. Each row and tile keeps its content in place.
///
/// At rest on a row the row draws the selection itself, so it scrolls, opens
/// and closes with the folder around it at no cost, as a tile does. The selector takes it
/// from there to move it, and gives it back where it lands; each hands over
/// in the update in which the row draws the change, so the selection never
/// shows twice, nor goes missing in between.
@MainActor
final class SidebarListSelection {
    // MARK: - Types

    /// Where the selection belongs for the tab it follows.
    private struct Seat {
        var pose: SidebarListSelectorPose
        /// The edge the tab's row lies past, or has begun to leave by.
        var edge: VerticalEdge
        /// How wide the row's surface is, and how tall the row, the room
        /// around its surface included.
        var rowSize: CGSize
    }

    /// Where the lead's row lies in the folder or the split that holds it.
    private struct NestedRow: Equatable {
        /// From the top of the entry that holds the row.
        var frame: CGRect
        /// Whether the row drew there, rather than the list telling as near
        /// as it can.
        var isMeasured: Bool
        /// What the entry was when the row lay there: its size, and what its
        /// folder shows.
        var entrySize: CGSize
        var folderShape: Int?
    }

    /// A hand-over that waits for a row to draw what it now shows.
    private struct HandOver {
        let lead: SidebarListLead
        let look: BrowserSidebarRowLook
        let finish: () -> Void
    }

    // MARK: - Static Variables

    /// How far through the glide a pin takes its tint or an offscreen row
    /// gives its content to the pill.
    private static let approachShare = 0.6
    /// How many times at most the row looks whether the selection has come
    /// that far, which a busy main thread keeps from setting out.
    private static let approachAttempts = 5
    /// How long a hand-over waits for its row, which may not be drawn.
    private static let handOverWait: Duration = .milliseconds(100)
    /// How long until the selection looks again whether the row it has
    /// reached has come to rest under it, and how many times.
    private static let landingWait: Duration = .milliseconds(25)
    private static let landingAttempts = 40
    /// How far inside the edge a press on the pill brings its tab.
    private static let revealMargin = CrestSpacing.small

    // MARK: - Variables

    weak var list: SidebarListView? {
        didSet {
            selector.scrollView = list?.scrollView
        }
    }
    let selector = SidebarListSelector()
    /// What the list's rows, and the pinned tiles, draw of the selection.
    let stage: BrowserSidebarSelectionStage

    private var lead: SidebarListLead?
    /// Where the lead's row last lay in a folder or a split. Read as the list
    /// lays its rows out, never as it scrolls.
    private var nestedRow: NestedRow?
    /// Where the selection last belonged: where a row at rest shows it.
    private var seat: Seat?
    /// Whether the list has placed the selection, after which it moves.
    private var hasPlaced = false
    private var style: SidebarListSelectorStyle?
    /// The scroll origin the latest seat was read at.
    private var scrolledTo: CGFloat = 0

    private var handOver: HandOver?
    private var handOverLimit: Task<Void, Never>?
    private var approach: Task<Void, Never>?
    private var landing: Task<Void, Never>?
    private var isRowReadScheduled = false
    /// The tab a press on the pill opened the saved section for, until the
    /// list lays its row out.
    private var returningID: UUID?
    /// Whether a lift held the rows still when the selection last followed.
    private var wasDragging = false
    /// What the pill last drew its arrow for.
    private var drawnEdge: VerticalEdge?
    private var drawnPill: SidebarListSelectorPose.Pill?
    /// Whether the selector's surface has yet to draw with the latest style.
    private var isGroundStale = true

    /// The entry the selection lies in, whose row's glow lies under the rows
    /// around it.
    var entryID: SidebarListEntry.ID? { lead?.entryID }

    private var reducesMotion: Bool {
        list?.configuration?.environment.accessibilityReduceMotion ?? false
    }

    /// Whether the selection goes from one tab to the next along its spring,
    /// rather than at once, as the person chose.
    private var glidesBetweenTabs: Bool {
        BrowserDeviceAppearanceStore.shared.animatesTabSelection
    }

    private var pill: SidebarListSelectorPose.Pill {
        SidebarListSelectorPose.Pill(
            iconSize: TabFaviconMetrics.defaultSize * BrowserSidebarDensity.current.contentScale)
    }

    // MARK: - Initializers

    init(stage: BrowserSidebarSelectionStage) {
        self.stage = stage
        stage.rowDidDraw = { [weak self] tabID, look in self?.rowDidDraw(tabID, look) }
        stage.rowDidMove = { [weak self] id in self?.rowDidMove(id) }
        stage.tileAccentDidChange = { [weak self] id in self?.tintPin(id) }
        stage.willEditRow = { [weak self] id in
            guard let self, let list, let lead, lead.id == id, let row = rowFrame(of: lead),
                row.minY < list.scrollOrigin || row.maxY > list.scrollOrigin + list.bounds.height
            else { return }
            revealRow()
        }
        stage.rowDidEndRenaming = { [weak self] id in self?.rowDidEndRenaming(id) }
        selector.didArrive = { [weak self] in self?.didArrive() }
        stage.take(by: self)
    }

    // MARK: - Actions - Configuring

    /// Takes what the list's rows now draw with, and draws with it where it
    /// differs, or where the rest of the rows' environment may have changed.
    func restyle(_ style: SidebarListSelectorStyle, always: Bool = false) {
        guard always || style != self.style || pill != drawnPill else { return }
        self.style = style
        drawnPill = pill
        isGroundStale = true
        // One that is away draws as it next comes out.
        if selector.isOut { drawSelector() }
        guard selector.isOut, let lead, let seat else {
            drawnEdge = nil
            return
        }
        carry(lead, seat: seat)
        drawPress(at: seat.edge, turns: false, always: true)
    }

    /// Lets go of everything under way.
    func disconnect() {
        lead(nil)
        endTransitions()
        stage.forgetRenaming()
        selector.withdraw()
        if let lead { release(lead) }
        lead = nil
        seat = nil
        nestedRow = nil
        returningID = nil
        hasPlaced = false
    }

    /// Leads the pinned tiles, but for those `shownElsewhere`, or lets them
    /// go for nil, while the stage is this list's.
    private func lead(_ shownElsewhere: Set<UUID>?) {
        guard stage.isHeld(by: self) else { return }
        stage.leadTiles(shownElsewhere: shownElsewhere)
    }

    /// Whether the Space's pinned tiles stand outside the list's side, in a
    /// bar, a rail or the far side of a customized layout, which a move to
    /// them rises over the window to reach.
    private var tilesStandElsewhere: Bool {
        guard let parts = list?.configuration?.environment.browserLayoutSpaceParts, parts.side != nil else {
            return false
        }
        return !parts.shows(.pinnedTabs)
    }

    // MARK: - Actions - Following

    /// Takes the selection to where the window's shown tab now lies, after
    /// the list read or laid out its rows, or took another size.
    func follow(animated: Bool) {
        guard let list, let configuration = list.configuration, !list.bounds.isEmpty else {
            // Without room for the list, no one moves the selection to a tile.
            return lead(nil)
        }
        // Each row shown draws its own.
        guard !list.showsSeveralSelected else { return disconnect() }
        // Once each tile that the list leads knows what it draws.
        defer { lead(list.pinsShownElsewhere) }
        selector.risesToTiles = tilesStandElsewhere
        let animates = animated && hasPlaced && list.window != nil && !reducesMotion
        hasPlaced = true
        selector.takesPresses = list.drag == nil
        let left = lead
        // Nothing follows a tile at rest, so where it lies is read as the
        // selection leaves it.
        if let left, left.isPin, !selector.isOut, let place = tileSeat(of: left) { seat = place }
        let next = list.shown.flatMap { $0.isPin || entryFrame(of: $0) != nil || isInClosedSection($0) ? $0 : nil }
        if next != left {
            nestedRow = nil
            lead = next
            list.lowerSelectedRow()
        }
        let isClosedAway = next.map { isInClosedSection($0) } ?? false
        if isClosedAway { nestedRow = nil }
        let returns = returningID != nil && returningID == next?.id
        if !returns || !isClosedAway { returningID = nil }
        if let next { readRow(of: next) }
        // The rows a lift held still take their places as it ends, and none
        // says so.
        if wasDragging, list.drag == nil { readRowSoon() }
        wasDragging = list.drag != nil
        stage.forgetRows(beyond: configuration.context.space.tabs.models.count) {
            configuration.context.space.shownTab($0) != nil
        }
        let place = next.flatMap { currentSeat(of: $0, at: list.scrollOrigin) }
        guard let next, place != nil || next.isPin else {
            return leave(from: left, animates: animates && glidesBetweenTabs)
        }
        // The lift takes the row, which draws its own selection, as does a
        // tile that makes room for a lift or has yet to be laid out.
        guard let target = place, list.drag.map({ next.isPin || next.isCarried(by: $0) }) != true else {
            endTransitions()
            seat = nil
            if let left, left.id != next.id { release(left) }
            stage.show(.selected, of: next.id)
            selector.withdraw()
            return
        }
        scrolledTo = list.scrollOrigin
        if left?.id == next.id {
            if selector.isOut {
                // Pinned or unpinned on the way there.
                if left?.isPin != next.isPin { selector.holdContent(crossesHeader: true) }
                if left != next { carry(next, seat: target) }
                if !next.isPin {
                    selector.fit(
                        target.rowSize, lead: contentLead(of: next, width: target.rowSize.width), at: target.pose)
                }
            }
            stay(on: next, at: target, animates: animates)
        } else {
            turn(from: left, to: next, at: target, animates: animates && glidesBetweenTabs)
        }
        // A row in a folder may yet lie elsewhere than estimated.
        if returns, !isClosedAway, target.pose.collapse > 0 || !next.isEntry { revealRow() }
    }

    /// The list scrolled under the selection, which keeps to its row, or to
    /// the edge the row went out by.
    func listDidScroll() {
        guard let list, let lead, !list.showsSeveralSelected, !list.bounds.isEmpty,
            list.drag.map({ lead.isCarried(by: $0) }) != true
        else { return }
        let origin = list.scrollOrigin
        // A tile stays where it is, and so does the way there, but for the
        // row the selection came from.
        guard !lead.isPin else {
            selector.scrollContent(by: scrolledTo - origin)
            scrolledTo = origin
            return
        }
        guard let target = currentSeat(of: lead, at: origin) else { return }
        let distance = origin - scrolledTo
        scrolledTo = origin
        // Where the selection takes a tab at once, a row the list brings into
        // view has it from the start, and brings it along.
        if selector.isOut, !glidesBetweenTabs, list.isScrollingItself, target.pose.collapse == 0 {
            endTransitions()
            seat = target
            stage.show(.selected, of: lead.id)
            selector.withdraw()
            return
        }
        // A wheel's glide, or the list's own, still shows the rows behind
        // where they have scrolled.
        let trail = list.scrollTrail
        let isDirect = trail == 0 && !list.isScrollingItself
        guard selector.isOut else {
            if trail != 0, target.pose.collapse > 0 { seat = currentSeat(of: lead, at: origin + trail, gathers: false) }
            stay(on: lead, at: target, animates: !reducesMotion && list.window != nil, follows: true)
            return
        }
        guard selector.isMoving, isDirect, target.pose.collapse == 0, let resting = selector.resting,
            resting.collapse == 0, abs(resting.frame.minY - distance - target.pose.frame.minY) < 0.5
        else {
            stay(on: lead, at: target, animates: !reducesMotion && list.window != nil, follows: isDirect)
            return
        }
        // On its way to a row in view: the way there scrolls with the row.
        selector.shift(by: -distance)
        seat = target
    }

    /// The list moved or took another size in the window, under a selection
    /// on its way to a tile, which lies elsewhere from it now.
    func viewportDidMove() {
        guard lead?.isPin == true, selector.isOut else { return }
        readRowSoon()
    }

    /// Keeps the selection on `lead`, whose place is now `target`. A scroll
    /// it `follows` gathers and spreads it as far as the row has gone.
    private func stay(on lead: SidebarListLead, at target: Seat, animates: Bool, follows: Bool = false) {
        let left = seat
        seat = target
        guard selector.isOut else {
            guard target.pose.collapse > 0 else {
                stage.show(.selected, of: lead.id)
                return
            }
            // The row begins to leave view: the selection takes it along.
            let start = left?.pose ?? target.pose
            carry(lead, seat: target)
            drawPress(at: target.edge, turns: false)
            selector.place(at: start)
            send(to: target, from: start, animates: animates, follows: follows)
            take(.carried, by: lead) { [weak self] in self?.selector.reveal() }
            return
        }
        guard let resting = selector.resting else { return }
        // A row the selection had reached, or is still on its way to, is the
        // selection's to carry again unless the approach has yet to take it.
        let look = awaitedLook(of: lead, at: target)
        if approach == nil, stage.askedLook(of: lead.id) != look {
            endHandOver()
            stage.show(look, of: lead.id)
            selector.reveal()
        }
        if !lead.isPin { selector.seatContent(at: target.pose) }
        guard resting != target.pose else {
            if !selector.isMoving { landIfSpread() }
            return
        }
        if !lead.isPin { drawPress(at: target.edge, turns: resting.collapse > 0.5) }
        send(to: target, from: resting, animates: animates, follows: follows && !selector.isMoving)
        if !selector.isMoving { landIfSpread() }
    }

    /// Takes the selection to `target` along its spring, or at once for a
    /// scroll it `follows` that gathers or spreads it only a little.
    private func send(to target: Seat, from start: SidebarListSelectorPose, animates: Bool, follows: Bool) {
        landing?.cancel()
        landing = nil
        let isLeap = abs(target.pose.collapse - start.collapse) >= SidebarListSelectorPose.followedCollapse
        if animates, !follows || isLeap {
            selector.move(to: target.pose)
        } else {
            selector.place(at: target.pose)
        }
    }

    /// Takes the selection from `left` to `next`, or from past the list's top
    /// to a row where no tab was shown.
    private func turn(from left: SidebarListLead?, to next: SidebarListLead, at target: Seat, animates: Bool) {
        guard let list else { return }
        endTransitions()
        let start = seat
        seat = target
        let hasStart = left == nil ? !next.isPin : start != nil
        guard animates, hasStart || selector.isOut else {
            if let left { release(left) }
            selector.withdraw()
            guard target.pose.collapse > 0 else {
                stage.show(.selected, of: next.id)
                return
            }
            stage.show(.carried, of: next.id)
            carry(next, seat: target)
            drawPress(at: target.edge, turns: false)
            selector.place(at: target.pose)
            selector.reveal()
            return
        }
        stage.show(.resting, of: next.id)
        if selector.isOut {
            if let left { release(left) }
            selector.reveal()
        } else if let left, let start {
            // From the row that shows it, which gives it up as it draws.
            depart(from: left, at: start)
        } else {
            carry(next, seat: target)
            selector.place(at: .beyondTop(of: list.bounds.size, pill))
            selector.reveal()
        }
        let wasGathered = (selector.resting?.collapse ?? 0) > 0.5
        let crossesHeader = left?.isPin == true || next.isPin
        // Over the window, the tiles' icons stay above the surface.
        if crossesHeader, selector.risesToTiles { selector.carry(tileIcons: tileIcons()) }
        selector.holdContent(crossesHeader: crossesHeader)
        carry(next, seat: target)
        // The arrow the selection leaves for a tile points where it did.
        if !next.isPin { drawPress(at: target.edge, turns: wasGathered) }
        selector.move(to: target.pose)
        // The row reads as any other until the selection mostly covers it, as
        // the selection's own clock tells: a main thread busy with the tab's
        // page holds the move back, and the wait here runs on.
        let approachTime = CrestMotion.selectionGlideTransition * Self.approachShare
        let coversAt = selector.time + approachTime
        approach = Task { @MainActor [weak self] in
            var wait = approachTime
            for _ in 0..<Self.approachAttempts {
                try? await Task.sleep(for: .seconds(wait))
                guard let self, !Task.isCancelled, lead?.id == next.id else { return }
                wait = coversAt - selector.time
                if wait <= 0 || !selector.isMoving { break }
            }
            guard let self else { return }
            approach = nil
            guard let seat else { return }
            stage.show(awaitedLook(of: next, at: seat), of: next.id)
            // The highlight now covers the pin. Start taking its color as the
            // last few points of the movement settle.
            if next.isPin { tintPin(next.id) }
        }
        if !selector.isMoving { landIfSpread() }
    }

    /// Takes the selection off the list, past its top, as the window shows no
    /// tab.
    private func leave(from left: SidebarListLead?, animates: Bool) {
        guard let list, let left else {
            // Without a lead a move under way is already on its way out.
            if !animates { selector.withdraw() }
            return
        }
        endTransitions()
        let start = seat
        seat = nil
        // A tile has no list to leave by.
        guard !left.isPin else {
            release(left)
            return selector.withdraw()
        }
        if animates, !selector.isOut, let start {
            depart(from: left, at: start)
        } else {
            release(left)
            guard animates, selector.isOut else { return selector.withdraw() }
            selector.reveal()
        }
        drawPress(at: .top, turns: false)
        selector.takesPresses = false
        selector.holdContent()
        selector.move(to: .beyondTop(of: list.bounds.size, pill))
    }

    /// What the tab of `lead` draws while the selection lies over it, or is
    /// about to, at `seat`. A row the selection carries leaves its place
    /// empty. A tile, and a row whose content stays in place, rest as they are
    /// until the selection lands.
    private func awaitedLook(of lead: SidebarListLead, at seat: Seat) -> BrowserSidebarRowLook {
        lead.isPin || (selector.holdsContent && seat.pose.collapse == 0) ? .resting : .carried
    }

    /// Stands the selector on the row of `left`, which shows the selection at
    /// `start`, and shows it as the row gives the selection up.
    private func depart(from left: SidebarListLead, at start: Seat) {
        carry(left, seat: start)
        selector.place(at: start.pose)
        take(.resting, by: left) { [weak self] in self?.selector.reveal() }
    }

    /// Has the row of `left` draw as any other, where nothing waits for it.
    private func release(_ left: SidebarListLead) {
        stage.show(.resting, of: left.id)
    }

    // MARK: - Actions - Landing

    private func didArrive() {
        guard lead != nil else {
            selector.withdraw()
            return
        }
        landIfSpread()
    }

    /// Gives the selection to its row once it lies over it, and the list has
    /// stopped moving the row.
    private func landIfSpread() {
        guard let lead, let seat, seat.pose.collapse == 0, selector.isOut else { return }
        approach?.cancel()
        approach = nil
        landing?.cancel()
        landing = nil
        let isMoving = isMoving(lead)
        if !isMoving, isDrawn(lead) { return land(at: lead) }
        stage.show(awaitedLook(of: lead, at: seat), of: lead.id)
        // A row its folder has yet to draw takes the selection once it says
        // where it lies.
        guard isMoving else { return }
        landing = Task { @MainActor [weak self] in
            for _ in 0..<Self.landingAttempts {
                try? await Task.sleep(for: Self.landingWait)
                guard let self, !Task.isCancelled else { return }
                if !self.isMoving(lead) { break }
            }
            guard let self, !Task.isCancelled, self.lead == lead, self.seat?.pose.collapse == 0 else { return }
            landing = nil
            guard isDrawn(lead) else { return }
            land(at: lead)
        }
    }

    /// Whether the list still moves the row of `lead`. A tile lies above it.
    private func isMoving(_ lead: SidebarListLead) -> Bool {
        !lead.isPin && list?.isMoving(lead.entryID) == true
    }

    /// While travelling, keep the ordinary highlight. Once the pin takes
    /// over, its own appearance animates subsequent changes of color.
    private func tintPin(_ id: UUID) {
        guard selector.isOut, approach == nil, let lead, lead.isPin, lead.id == id,
            !reducesMotion, let configuration = list?.configuration
        else { return }
        selector.tintPin(tileSurface(of: lead, configuration))
    }

    /// Hands the selection to the row of `reached`, as that draws it.
    private func land(at reached: SidebarListLead) {
        if reached.isPin {
            tintPin(reached.id)
            if selector.isMoving { return }
        }
        take(.selected, by: reached) { [weak self] in self?.selector.withdraw() }
    }

    // MARK: - Actions - Handing Over

    /// Has the row of `lead` draw `look`, and finishes the hand-over in the
    /// update that draws it, or at once for a row that is not drawn, or that
    /// neither takes the selection's surface nor gives it up.
    private func take(_ look: BrowserSidebarRowLook, by lead: SidebarListLead, finish: @escaping () -> Void) {
        endHandOver()
        guard isDrawn(lead), stage.askedLook(of: lead.id).drawsSurface != look.drawsSurface else {
            stage.show(look, of: lead.id)
            finish()
            return
        }
        // Set first, as the row may draw while it is asked to.
        handOver = HandOver(lead: lead, look: look, finish: finish)
        stage.show(look, of: lead.id)
        guard handOver != nil else { return }
        handOverLimit = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.handOverWait)
            guard let self, !Task.isCancelled else { return }
            finishHandOver()
        }
    }

    private func rowDidDraw(_ tabID: UUID, _ look: BrowserSidebarRowLook) {
        guard let handOver, handOver.lead.id == tabID, handOver.look == look else { return }
        finishHandOver()
    }

    private func finishHandOver() {
        let finished = handOver
        endHandOver()
        finished?.finish()
    }

    private func endHandOver() {
        handOver = nil
        handOverLimit?.cancel()
        handOverLimit = nil
    }

    private func endTransitions() {
        endHandOver()
        approach?.cancel()
        approach = nil
        landing?.cancel()
        landing = nil
    }

    // MARK: - Actions - Drawing

    private func drawSelector() {
        guard let style, let configuration = list?.configuration else { return }
        isGroundStale = false
        selector.draw(
            SidebarListSelector.Surface(
                ground: SidebarListHostedView(
                    content: SidebarListSelectorGround(context: configuration.context),
                    environment: configuration.environment),
                style: style),
            pill: pill)
    }

    /// The surface of a selected tile in the accent the tile of `lead` last
    /// drew with.
    private func tileSurface(
        of lead: SidebarListLead, _ configuration: SidebarListView.Configuration
    ) -> SidebarListSelector.Surface {
        let (context, environment) = (configuration.context, configuration.environment)
        let accent =
            stage.tileAccent(of: lead.id)
            ?? SidebarListSelectorStyle.accent(of: context, presentation: environment.sidebarSpacePresentation)
        return SidebarListSelector.Surface(
            ground: SidebarListHostedView(
                content: SidebarListSelectorGround(context: context, tileAccent: accent), environment: environment),
            style: SidebarListSelectorStyle(context: context, environment: environment, tileAccent: accent))
    }

    /// Has the selector carry the row of `lead`, as it is drawn at `seat`, or
    /// lie on the surface of its tile.
    private func carry(_ lead: SidebarListLead, seat: Seat) {
        guard let list, let configuration = list.configuration else { return }
        if lead.isPin {
            selector.stand(on: tileSurface(of: lead, configuration))
        } else {
            selector.carry(
                SidebarListSelector.Cargo(
                    tabID: lead.id,
                    picture: SidebarListHostedView(
                        content: SidebarListSelectorRow(lead: lead, context: configuration.context),
                        environment: configuration.environment),
                    size: seat.rowSize, lead: contentLead(of: lead, width: seat.rowSize.width), place: seat.pose))
        }
        if isGroundStale { drawSelector() }
    }

    /// Draws the pill's arrow toward the row past `edge`.
    private func drawPress(at edge: VerticalEdge, turns: Bool, always: Bool = false) {
        guard always || edge != drawnEdge, let environment = list?.configuration?.environment else { return }
        drawnEdge = edge
        selector.draw(
            press: SidebarListHostedView(
                content: SidebarListSelectorPress(pill: pill, edge: edge, turns: turns && !reducesMotion) {
                    [weak self] in self?.revealRow()
                }, environment: environment))
    }

    // MARK: - Actions - Geometry

    /// Where the row of `lead` puts the selection while the list shows from
    /// `origin`: over the row, and as much of the way into the pill as the
    /// row has gone out of view when it `gathers`. Nil while the list has no
    /// place for the row. A tile's place is the tile itself.
    private func currentSeat(of lead: SidebarListLead, at origin: CGFloat, gathers: Bool = true) -> Seat? {
        guard !lead.isPin else { return tileSeat(of: lead) }
        guard let list, let place = rowFrame(of: lead) else { return nil }
        let size = list.bounds.size
        let row = place.offsetBy(dx: 0, dy: -origin)
        let separation = BrowserSidebarDensity.current.rowSeparation(
            hasBorders: BrowserDeviceAppearanceStore.shared.tabs.borders.bordersEveryTab)
        let surface = row.insetBy(dx: lead.surfaceInset, dy: separation / 2)
        let pose = SidebarListSelectorPose(
            frame: surface, cornerRadius: BrowserSidebarMetrics.layerCornerRadius(depth: lead.layerDepth),
            lead: contentLead(of: lead, width: surface.width))
        let rowSize = CGSize(width: max(1, surface.width), height: row.height)
        let edge = SidebarListSelectorPose.edge(ofRow: surface, in: size)
        var collapse = SidebarListSelectorPose.collapse(ofRow: surface, in: size, reducesMotion: reducesMotion)
        // A row that shows its name being edited keeps the selection, which
        // would hide the field with the row.
        if SidebarListSelectorPose.shareOutOfView(ofRow: surface, in: size) < 1, stage.renamingTabID == lead.id {
            collapse = 0
        }
        // The pill scrolls the list when pressed, and a picture doesn't scroll.
        if list.isPicture { collapse = 0 }
        return Seat(
            pose: pose.gathered(by: gathers ? collapse : 0, at: edge, of: size, into: pill), edge: edge,
            rowSize: rowSize)
    }

    /// Where the pinned tile of `lead` puts the selection: over the tile, in
    /// its shape, above the list, as this Space's page last laid it out. Nil
    /// while the page shows no such tile.
    private func tileSeat(of lead: SidebarListLead) -> Seat? {
        guard let frame = tileFrame(of: lead.rowID) else { return nil }
        let cornerRadius = stage.tileCornerRadius(of: lead.id) ?? BrowserSidebarMetrics.layerCornerRadius()
        let pose = SidebarListSelectorPose(
            frame: frame, cornerRadius: min(cornerRadius, frame.width / 2, frame.height / 2),
            lead: contentLead(of: lead, width: frame.width))
        return Seat(pose: pose, edge: .top, rowSize: frame.size)
    }

    /// Where the pinned tile of `rowID` lies over the list's place, as this
    /// Space's page last laid it out, or nil while the page shows no such
    /// tile.
    private func tileFrame(of rowID: BrowserSidebarReorderItemID) -> CGRect? {
        guard let list, let configuration = list.configuration, !list.viewportFrame.isEmpty,
            let tile = configuration.interaction.sidebarReorderState.geometry.frame(
                ofRow: rowID, in: configuration.context.assignment, scrollRegionID: nil), !tile.isEmpty
        else { return nil }
        // SwiftUI draws each edge of the tile, and places the list, on the
        // pixel nearest it.
        let scale = list.window?.backingScaleFactor ?? 1
        let onPixel = { (length: CGFloat) in (length * scale).rounded() / scale }
        let drawn = CGRect(
            x: onPixel(tile.minX), y: onPixel(tile.minY), width: onPixel(tile.maxX) - onPixel(tile.minX),
            height: onPixel(tile.maxY) - onPixel(tile.minY))
        return drawn.offsetBy(dx: -onPixel(list.viewportFrame.minX), dy: -onPixel(list.viewportFrame.minY))
    }

    /// The icons of the Space's pinned tiles, each where its tile lies over
    /// the list's place, for a selection that rises over the window to them.
    private func tileIcons() -> SidebarListSelector.TileIcons? {
        guard let configuration = list?.configuration else { return nil }
        let context = configuration.context
        let placed = context.space.shownPins.compactMap { tab in tileFrame(of: .tab(tab.id)).map { (tab, $0) } }
        guard let room = placed.map(\.1).reduce(CGRect?.none, { $0?.union($1) ?? $1 }) else { return nil }
        let tiles = placed.map { tab, frame in
            SidebarListSelectorTileIcons.Tile(tab: tab, frame: frame.offsetBy(dx: -room.minX, dy: -room.minY))
        }
        return SidebarListSelector.TileIcons(
            picture: SidebarListHostedView(
                content: SidebarListSelectorTileIcons(tiles: tiles, context: context),
                environment: configuration.environment),
            room: room)
    }

    /// Where the entry that holds the row of `lead` lies, or nil where the
    /// list has no such entry or has yet to lay it out.
    private func entryFrame(of lead: SidebarListLead) -> CGRect? {
        guard let list, let index = list.entryIndex[lead.entryID], list.frames.indices.contains(index) else {
            return nil
        }
        return list.frames[index]
    }

    /// Where the row of `lead` lies in the list's content, as it last drew
    /// there or as near as the list can tell.
    private func rowFrame(of lead: SidebarListLead) -> CGRect? {
        guard let entry = entryFrame(of: lead) else {
            guard let list, isInClosedSection(lead) else { return nil }
            // Past the top, further than the list can be pulled down.
            return CGRect(
                x: 0, y: -list.bounds.height * 2, width: list.bounds.width,
                height: list.tabRowHeight ?? pill.size.height)
        }
        guard !lead.isEntry, let nestedRow else { return entry }
        return nestedRow.frame.offsetBy(dx: entry.minX, dy: entry.minY)
    }

    /// Whether the tab of `lead` lies in the saved section while that is
    /// closed, which lists no entry for it. The Start Page never has one.
    private func isInClosedSection(_ lead: SidebarListLead) -> Bool {
        list?.entryIndex[lead.entryID] == nil && lead.tab.placement.isCollapsible && !lead.tab.isStartPage
    }

    /// Whether the list draws the row of `lead` now, and so draws a change
    /// of its look.
    private func isDrawn(_ lead: SidebarListLead) -> Bool {
        guard !lead.isPin else { return tileSeat(of: lead) != nil }
        guard let list, list.hosts(lead.entryID), list.configuration?.context.space.tabs.contains(lead.id) == true
        else { return false }
        return lead.isEntry || list.reorder.contentFrame(of: lead.rowID, in: lead.entryID) != nil
    }

    /// Reads where the row of `lead` lies in its folder or split. A row that
    /// drew there keeps its place until it says it moved, and while its entry
    /// is out of view, until the entry changes; `rereads` reads it anew.
    private func readRow(of lead: SidebarListLead, rereads: Bool = false) {
        guard let list, !lead.isEntry, let entry = entryFrame(of: lead), let space = list.configuration?.context.space
        else { return }
        let shape = list.folderShapes[lead.entryID]
        let isHosted = list.hosts(lead.entryID)
        var known = nestedRow.flatMap { $0.isMeasured ? $0 : nil }
        if rereads || known == nil, let row = list.reorder.contentFrame(of: lead.rowID, in: lead.entryID) {
            known = NestedRow(
                frame: row.offsetBy(dx: -entry.minX, dy: -entry.minY), isMeasured: true, entrySize: entry.size,
                folderShape: shape)
        } else if isHosted ? rereads : known?.entrySize != entry.size || known?.folderShape != shape {
            known = nil
        }
        nestedRow =
            known.map { NestedRow(frame: $0.frame, isMeasured: true, entrySize: entry.size, folderShape: shape) }
            ?? NestedRow(
                frame: estimatedRow(of: lead, in: entry, of: space, list: list), isMeasured: false,
                entrySize: entry.size, folderShape: shape)
    }

    /// Where the row of `lead` falls in `entry`, from the entry's top, as tall
    /// and as wide as a row is there.
    private func estimatedRow(
        of lead: SidebarListLead, in entry: CGRect, of space: SpaceModel, list: SidebarListView
    ) -> CGRect {
        let closedFolderID = lead.closedFolderID(in: space)
        let estimate = list.reorder.estimatedRow(
            of: closedFolderID ?? lead.id, in: lead.entryID, at: entry, of: space)
        let inset = lead.isSplitMember ? BrowserSidebarMetrics.containerPadding : 0
        let leading = CGFloat(lead.folderIDs.count) * BrowserFolderLayout.nestingIndent + inset
        let height = min(estimate.height, list.tabRowHeight ?? estimate.height)
        // A closed folder keeps the row under its title.
        let top = closedFolderID == nil ? estimate.minY : estimate.maxY - height
        return CGRect(
            x: leading, y: top - entry.minY, width: max(1, entry.width - leading * 2), height: height)
    }

    /// How far past the leading edge of its surface, `width` wide, the row of
    /// `lead` begins its favicon. A tile's is larger than a row's, and centers
    /// where a row's would in the middle of the tile.
    private func contentLead(of lead: SidebarListLead, width: CGFloat) -> CGFloat {
        guard !lead.isPin else { return (width - pill.iconSize) / 2 }
        let capabilities = list?.configuration?.context.capabilities
        return (capabilities?.tabRowMetrics.contentLeadingInset ?? 0) + lead.contentIndent
    }

    /// A row inside a folder or a split, or a tile, was laid out, or went.
    private func rowDidMove(_ id: BrowserSidebarReorderItemID) {
        // A row that went before it drew that it gave the selection up.
        if let handOver, id == handOver.lead.rowID, !handOver.look.drawsSurface, !isDrawn(handOver.lead) {
            finishHandOver()
        }
        guard let lead, id == lead.rowID, !lead.isEntry else { return }
        readRowSoon()
    }

    /// Reads the lead's row anew once the layout that moved it is done, and
    /// however many rows it moved.
    private func readRowSoon() {
        guard !isRowReadScheduled else { return }
        isRowReadScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            isRowReadScheduled = false
            // A lift holds what was registered still. A tile lies where it
            // registered, which following it reads.
            guard let list, list.drag == nil, let lead, !lead.isEntry else { return }
            let before = nestedRow
            readRow(of: lead, rereads: true)
            // The selection may wait over the row for it to draw.
            if before != nestedRow || selector.isOut { follow(animated: true) }
        }
    }

    // MARK: - Actions - Editing

    /// Follows the row again once its rename ends, which no scroll or layout
    /// may say, and after the update that ends it.
    private func rowDidEndRenaming(_ tabID: UUID) {
        guard lead?.id == tabID else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, lead?.id == tabID else { return }
            follow(animated: true)
        }
    }

    // MARK: - Actions - Revealing

    /// Brings the tab's row back into view, as a press on the pill asks: a
    /// row the list stands itself just inside the edge it went out by, and
    /// one in a folder or a split as a reveal finds it. The selection
    /// spreads over the row as the list brings it in. A closed saved section
    /// opens first, and the list returns to the row once it lays that out.
    private func revealRow() {
        guard let list, let lead, list.drag == nil else { return }
        guard let row = entryFrame(of: lead) else {
            guard isInClosedSection(lead), let context = list.configuration?.context, context.isCurrentAndUnlocked,
                context.browser.setSavedTabsExpanded(true, matching: context.assignment)
            else { return }
            returningID = lead.id
            return
        }
        guard lead.isEntry else {
            list.reorder.returnToShownTab(animates: !reducesMotion)
            return
        }
        list.reorder.cancelReveal()
        let height = list.bounds.height
        let offset =
            row.minY < list.scrollOrigin ? row.minY - Self.revealMargin : row.maxY - height + Self.revealMargin
        list.scroll(to: offset, animates: !reducesMotion)
    }
}

import SwiftUI

/// One piece of a customized layout: the room it takes where it stands,
/// sized on the grid, filled by the renderer of its role, which
/// ``BrowserLayoutComponentRegistry`` names. The renderer draws the piece's
/// content within the slot the piece gives it, so the piece tells no kind of
/// component from another.
struct BrowserLayoutPieceView: View {
    // MARK: - Variables

    let piece: LayoutPiece
    let form: BrowserLayoutPieceForm
    let context: BrowserLayoutPieceContext

    @Environment(\.browserSidebarWidgetRuntime) private var widgetRuntime
    @Environment(\.browserLayoutGrid) private var grid
    @Environment(\.browserLayoutColumns) private var columns
    @Environment(\.browserLayoutSpansRows) private var spansRows
    @Environment(\.browserLayoutBand) private var band
    @Environment(\.browserLayoutHiddenButtons) private var hiddenButtons
    @State private var sizings = BrowserLayoutAnswers<MeasureSizing>()
    @State private var buttonPlaces = BrowserLayoutAnswers<PlaceActions>()
    @State private var reaches = BrowserLayoutAnswers<MeasureReach>(capacity: 8)

    private var model: BrowserRootModel { context.model }
    private var kind: LayoutPieceKind { piece.kind }

    // MARK: - Actions - Presentation

    var body: some View {
        // A widget across a bar or down a rail shows only while it has
        // something to show, and keeps no room while it hasn't. Nor does a
        // button its run leaves out, or a group it leaves out whole.
        if !isAbsentWidget, !isLeftOut {
            let reach = pinReach
            if reach != 0 {
                sized(by: facts(reachingPins: reach))
                    .transition(
                        piece.hides ? .scale(scale: CrestMotion.entranceScale).combined(with: .opacity) : .opacity)
            }
        }
    }

    /// Whether the piece is a button its run leaves out while it can't run.
    private var isLeftOut: Bool {
        !context.isInEditor && hiddenButtons?.leavesOut(piece) == true
    }

    /// The piece as its role's renderer draws it, and in the editor as it
    /// stands in for what it shows, within the slot it gives: the piece, where
    /// it stands, what `sizing` gives a control's plate and its pins' lines,
    /// and where `facts` have the core place its buttons.
    private func content(_ sizing: LayoutPieceSizing, by facts: LayoutSizingFacts) -> some View {
        BrowserLayoutComponentRegistry(
            slot: BrowserLayoutComponentSlot(
                piece: piece, form: form, context: context, grid: grid, plate: plate(sizing), lines: lines,
                columns: columns ?? grid.count, spansRows: spansRows, places: places(by: facts)))
    }

    /// Where each button the piece is stands and takes a press, as the core
    /// places them where `facts` say the piece draws, without those its run
    /// leaves out. None for a piece that is no button, or one a field holds.
    private func places(by facts: LayoutSizingFacts) -> [LayoutActionPlace] {
        guard piece.actions != nil, !form.isHeld else { return [] }
        let hidden = context.isInEditor ? [] : hiddenButtons?.ids ?? []
        let query = PlaceActions(
            piece: piece, facts: facts, hidden: piece.buttons.map(\.id).filter(hidden.contains),
            band: Double(band.depth))
        return buttonPlaces.answer(to: query, from: model.browser.core)?.places ?? []
    }

    /// Whether the piece is a widget across a bar or down a rail with
    /// nothing to show, outside the editor, which draws it always.
    private var isAbsentWidget: Bool {
        kind.isConditional && form != .column && !context.isInEditor
            && context.frontWidget(of: kind, in: widgetRuntime) == nil
    }

    // MARK: - Actions - Size

    /// The piece on the grid: a control in its cells, a piece sized in
    /// units across its row as wide as they reach, and down a rail, or a
    /// side in the editor, as tall as they reach, or shorter where its side
    /// runs short.
    private func sized(by facts: LayoutSizingFacts) -> some View {
        let sizing = sizing(by: facts)
        let unitsWidth = sizing.unitsWidth.map { CGFloat($0) }
        let unitsHeight = sizing.unitsHeight.map { CGFloat($0) }
        return content(sizing, by: facts)
            .frame(
                width: unitsWidth == nil ? sizing.fixedWidth.map { CGFloat($0) } : nil,
                height: sizing.fixedHeight.map { CGFloat($0) }
            )
            .frame(
                minWidth: sizing.leastWidth.map { CGFloat($0) }, maxWidth: sizing.growsAcross ? .infinity : unitsWidth,
                minHeight: sizing.leastHeight.map { CGFloat($0) }, idealHeight: unitsHeight,
                maxHeight: sizing.growsDown ? .infinity : unitsHeight
            )
            .modifier(CrestTooltipCrowding(axis: tooltipAxis))
    }

    /// The way the tooltips of the piece's buttons open past all of it: beside
    /// a rail, whose buttons stand under one another, and under or over a
    /// group. Nil for any other piece, and in the editor, which names its
    /// pieces itself.
    private var tooltipAxis: Axis? {
        guard !context.isInEditor else { return nil }
        return form.isRail ? .horizontal : piece.isGroup ? .vertical : nil
    }

    /// How the piece sizes where it draws, as its component sizes it in
    /// the core: the width and height it stands at, or those its units
    /// reach while there is room and the least it gives way to, and whether
    /// it takes what its row or its column leaves. The window's placement
    /// says so for every piece but the pinned tabs, so a resize asks nothing.
    private func sizing(by facts: LayoutSizingFacts) -> LayoutPieceSizing {
        sizings.answer(
            to: MeasureSizing(piece: piece, facts: facts), known: context.plan.sizing(of: piece.id, by: facts),
            from: model.browser.core)
            ?? LayoutPieceSizing(
                fixedWidth: nil, unitsWidth: nil, leastWidth: nil, growsAcross: false, growsDown: false,
                fixedHeight: nil, unitsHeight: nil, leastHeight: nil)
    }

    /// Where the piece draws, which the core sizes it and places its buttons
    /// by, its pins reaching as far as `pinReach`.
    private func facts(reachingPins pinReach: CGFloat?) -> LayoutSizingFacts {
        LayoutSizingFacts(
            form: form.layoutForm, isHeld: form.isHeld, grid: grid.facts, spansRows: spansRows,
            sharesBar: band.sharesBar, inSide: form.isInSide, inEditor: context.isInEditor,
            pinReach: pinReach.map { Double($0) },
            drawing: BrowserLayoutPlan.drawingFacts(spaceCount: context.sidebar.availableSpaces.count))
    }

    /// The plate a control's button fills: its columns across a row or a
    /// bar, a cell tall, and a cell down a rail.
    private func plate(_ sizing: LayoutPieceSizing) -> CGSize {
        if form.isHeld { return BrowserSiteControlMetrics.triggerSize }
        return CGSize(
            width: sizing.fixedWidth.map { CGFloat($0) } ?? BrowserLayoutPlan.unit, height: BrowserLayoutPlan.unit)
    }

    /// How far the pinned tabs reach across a bar or a row, or down a rail:
    /// their Space's cells, and while a Space swipe moves, from the
    /// Space it leaves to the one it heads for along the swipe, so the room
    /// beside them gives and takes as it goes. None while there are none;
    /// nil for any other piece, or pins down a wide side.
    private var pinReach: CGFloat? {
        guard kind.role.standsAsPins, form != .column else { return nil }
        return context.swipe?.eased(in: model.browser) { reach(ofPins: pinCells(in: $0)) }
            ?? reach(ofPins: pinCells(in: context.space))
    }

    /// How far `cells` pins reach along their line, as the core measures
    /// them.
    private func reach(ofPins cells: Int) -> CGFloat {
        let query = MeasureReach(piece: piece, form: form.layoutForm, grid: grid.facts, lines: lines, cells: cells)
        return CGFloat(reaches.answer(to: query, from: model.browser.core) ?? 0)
    }

    /// How many cells the pinned tabs of `space` take across a bar or a
    /// row, or down a rail.
    private func pinCells(in space: SpaceModel?) -> Int {
        BrowserLayoutPinStrip.cells(
            pins: space?.shownPins.count ?? 0, form: form, grid: grid, holds: Int(piece.units) * lines,
            showsPlaces: context.isInEditor,
            isLocked: space.map { context.sidebar.spaceAccess.isLocked($0) } ?? false,
            carryingTab: space.map(model.sidebarInteraction.carriesTab(into:)) ?? false,
            aimingTab: space.map(model.sidebarInteraction.aimsTab(into:)) ?? false, lines: lines)
    }

    /// How many rows of cells the piece's pins stand in across a bar: both
    /// of a two-row bar's where it takes them, and one anywhere else.
    private var lines: Int {
        spansRows && form.isAcross ? LayoutEdge.maximumBarRows : 1
    }
}

import SwiftUI

/// The window's chrome as the core's device layout gives it: the side the
/// sidebar's card holds, the side across the window from it, the bars along
/// the page's top and bottom, and what holds each corner where a side and a
/// bar meet. The window draws every piece of its chrome from it, the
/// person's own layout and the one their settings describe alike.
@MainActor
struct BrowserLayoutPlan {
    // MARK: - Static Variables

    /// The width and height of one cell of the layout's grid: a button's,
    /// as today's sidebar draws its buttons.
    nonisolated static let unit = CGFloat(LayoutPieceKind.unitPoints)
    /// The room between two cells side by side in a row, and between two
    /// cells one above the other in a rail.
    nonisolated static let gutter = CGFloat(LayoutPieceKind.gapPoints)
    /// The band a row of chrome takes: as tall as the window's title bar.
    nonisolated static let rowHeight = CGFloat(LayoutPieceKind.rowPoints)
    /// How tall a field stands in its row, its cells centred on it: the
    /// address field and the Space switcher's capsule.
    nonisolated static let fieldHeight = CGFloat(LayoutPieceKind.fieldPoints)
    /// The room from a wide side's full-width pieces to its edges, and
    /// between two rows of a bar's cells.
    nonisolated static let sideInset = CGFloat(LayoutPieceKind.sideInsetPoints)
    /// The room down a side between two of its pieces, and between them and
    /// the side's top and bottom: the gap today's sidebar keeps between the
    /// address field and the pinned tabs, at the person's spacing.
    static var blockGap: CGFloat { BrowserSidebarMetrics.topSectionGap }
    /// The band of a bar's first row: one unit deep, as tall as the window's
    /// title bar, whose middle the window's own buttons stand on, so the
    /// bar's row has as much room above it as below, and as deep as a rail
    /// is wide.
    nonisolated static let titleBarHeight = CGFloat(LayoutEdge.unitDepth)
    /// The room between two rows' fields in a bar, which sets their cells a
    /// side's inset apart.
    nonisolated static var rowGap: CGFloat { sideInset - (fieldHeight - unit) }
    /// Where the window's own buttons stand from the window's leading edge,
    /// as AppKit lays them out.
    nonisolated static let windowButtonsStart: CGFloat = 19
    /// The narrowest the page gets: the window keeps the sides and this much
    /// between them, and in full screen, where the window can't grow, the
    /// side across from the sidebar gives way to keep it.
    nonisolated static let minimumPageWidth = CGFloat(LayoutMeasures.leastPageWidth)
    /// The strip along the window's edge that shows a bar hidden until
    /// pointed at.
    nonisolated static let revealStrip: CGFloat = 5
    /// How large a Space's crest draws in its cell down a rail, or alone.
    nonisolated static let railCrest: CGFloat = 18
    /// How tall the Widgets piece stands down a wide side in the editor: the
    /// deck's front widget in the look the person chose.
    static var widgetsHeight: CGFloat {
        CGFloat(BrowserDeviceAppearanceStore.shared.widgetLook.points)
    }
    /// The corners of a piece's plate in the layout editor.
    static var plateRadius: CGFloat { CrestRadius.compact + 2 }
    /// The corners of the tab strip's chips and the pinned tabs' tiles across
    /// a bar and down a rail, and of their selection, a split's outline and
    /// an open folder's band around them: the person's corner setting, as a
    /// tab in a sidebar folder wears it, up to a capsule.
    static var chipRadius: CGFloat {
        min(CGFloat(BrowserDeviceAppearanceStore.shared.cornerRadius), BrowserLayoutGrid.plateHeight / 2)
    }
    /// How far the layout editor's plate under the pinned tabs holds their
    /// tiles in from its edge, as a container holds what it contains.
    static var tileInset: CGFloat { BrowserSidebarMetrics.containerPadding }
    /// How far `units` grid units reach, with the gutters between them.
    nonisolated static func span(_ units: Int) -> CGFloat {
        CGFloat(units) * unit + CGFloat(max(0, units - 1)) * gutter
    }

    /// The narrowest a window ever draws a piece of `kind`, across a row or
    /// down a side: a cell for one that stands a cell for each pin.
    nonisolated static func leastWidth(of kind: LayoutPieceKind) -> CGFloat {
        kind.role.holdsPins ? unit : min(span(Int(kind.sideColumns)), CGFloat(kind.minimumWidth))
    }

    /// How tall `piece` stands down a wide side at the rows it is given,
    /// for a piece that may grow there but doesn't; nil for one that grows
    /// or draws its own height, as pins do, their grid as tall as they are.
    static func rowsHeight(of piece: LayoutPiece) -> CGFloat? {
        guard piece.kind.controlUnits == nil, !piece.grows, piece.kind.side?.grows == true,
            !piece.kind.role.holdsPins
        else { return nil }
        let rows = max(1, Int(piece.units))
        return rowPitch(of: piece.kind).map { CGFloat(rows) * $0 } ?? span(rows)
    }

    /// How far apart the rows of a piece of `kind` stand down a wide side,
    /// where its rows are what it lists rather than grid cells: tab rows,
    /// the Space's title the first, at the person's tab size and spacing.
    /// Nil for a kind whose rows are grid cells.
    static func rowPitch(of kind: LayoutPieceKind) -> CGFloat? {
        guard kind.role.countsTabRows else { return nil }
        let density = BrowserSidebarDensity.current
        let separation = density.rowSeparation(
            hasBorders: BrowserDeviceAppearanceStore.shared.tabs.borders.bordersEveryTab)
        return density.rowHeight(base: CrestLayout.sidebarRowHeight, touch: false) + CGFloat(separation)
    }

    /// The room above and below a bar's fields in its first row's band,
    /// along the window's top and bottom alike.
    nonisolated static var barRowInset: CGFloat { (titleBarHeight - fieldHeight) / 2 }

    /// How tall a bar of `rows` rows stands: its first row's band, one unit
    /// deep, and a field and the room between rows for each further row.
    nonisolated static func barHeight(rows: Int) -> CGFloat {
        rows <= 0 ? 0 : titleBarHeight + CGFloat(rows - 1) * CGFloat(LayoutEdge.barRowPitch)
    }

    /// The room between a bar's two rows of cells, which what stands in
    /// both rows' cells keeps between its own: from one row's cells to the
    /// next's.
    nonisolated static var barLineSpacing: CGFloat { CGFloat(LayoutEdge.barRowPitch) - unit }

    /// How tall a piece that takes both rows of a two-row bar stands: two
    /// fields and the room between them.
    nonisolated static var spanningHeight: CGFloat {
        CGFloat(LayoutEdge.maximumBarRows) * fieldHeight + CGFloat(LayoutEdge.maximumBarRows - 1) * rowGap
    }

    /// How the window draws its layout's pieces wherever they stand, which
    /// the core sizes them by, while it switches between `spaceCount` Spaces.
    static func drawingFacts(spaceCount: Int) -> LayoutDrawingFacts {
        LayoutDrawingFacts(
            heldWidth: Double(BrowserSiteControlMetrics.triggerSize.width),
            heldHeight: Double(BrowserSiteControlMetrics.triggerSize.height),
            spanningHeight: Double(spanningHeight), widgetsHeight: Double(widgetsHeight),
            tabRowPitch: Double(rowPitch(of: .openTabs) ?? 0), spaceCount: spaceCount)
    }

    /// Whether `piece` takes both rows of a two-row bar, as a piece with a
    /// form for that does at that breadth.
    nonisolated static func spansRows(_ piece: LayoutPiece) -> Bool {
        (piece.kind.spansBarRows || piece.isGroup) && piece.breadth == LayoutEdge.maximumBarRows
    }

    // MARK: - Variables

    let layout: DeviceLayout
    /// The pieces no row folds away, as the core names them.
    let keptInView: [UUID]
    /// The pieces a row's More menu has a row for once the row folds them
    /// away, as the core names them.
    let offeredInMore: [UUID]
    /// The bars that always show, whatever their regions say of hiding, as
    /// the core names them.
    let keptShown: [LayoutEdge]
    /// Whether the open tabs stand under the shown Space's title, which
    /// folds its saved tabs away, as the core says.
    let showsSpaceTitle: Bool
    /// The side the sidebar's card holds, as the core names it: the one with
    /// the Space's open tabs, or the first side open.
    private(set) var primary: Side?
    /// The side across the window from the sidebar.
    private(set) var secondary: Side?
    private(set) var top: Bar?
    private(set) var bottom: Bar?
    /// How the core places the layout in the window, once the window has a
    /// size; nil in the layout editor, which places its own.
    private(set) var placement: WindowPlacement?
    /// How narrow the page and the sides may stand, as the core measures the
    /// layout alone.
    private var layoutMeasures: LayoutMeasures?

    /// How narrow the page and the sides may stand, as the core places the
    /// window or, before it does, measures the layout alone.
    var measures: LayoutMeasures? { placement?.measures ?? layoutMeasures }
    /// The piece a page's prompts ask from, once the core places the
    /// window; nil where the layout has none.
    nonisolated var siteRoute: UUID? { placement?.siteRoute }
    /// Whether each page asks for itself, as the layout the core placed has
    /// no piece for its prompts to ask from.
    var pagesAskForThemselves: Bool { placement != nil && siteRoute == nil }
    /// The button new files pile on, as the core places the window.
    var newFilesCarrier: UUID? { placement?.newFilesCarrier }
    /// The window's edge the Library's own sidebar slides in from, as the
    /// core places the window: that of the side or the end of the bar that
    /// holds a button opening it.
    var libraryEdge: HorizontalEdge {
        placement.map { $0.libraryEdge == .trailing ? .trailing : .leading } ?? primary?.edge ?? .leading
    }

    // MARK: - Initializers

    /// The plan for `layout`, or one with no chrome before the core gives
    /// the window its layout, which it does before any window opens.
    @MainActor init(_ layout: DeviceLayout?) {
        let none = DeviceLayout(schema: 1, revision: 0, isCustomized: false, isReadOnly: true, regions: [], corners: [])
        let layout = layout ?? none
        let description = try? CrestCore.answer(DescribeLayout(layout: layout))
        self.init(description?.inWindow ?? layout, as: description)
    }

    /// The plan for `layout` as the layout editor draws it, with what only
    /// the editor shows.
    @MainActor init(editing layout: DeviceLayout) {
        self.init(layout, as: try? CrestCore.answer(DescribeLayout(layout: layout)))
    }

    /// The plan for `layout` as the core describes it.
    private init(_ layout: DeviceLayout, as description: LayoutDescription?) {
        self.layout = layout
        keptInView = description?.keptInView ?? []
        offeredInMore = description?.offeredInMore ?? []
        keptShown = description?.keptShown ?? []
        showsSpaceTitle = description?.showsSpaceTitle ?? true
        let sides = layout.regions.filter { $0.edge.isSide && $0.extent > 0 }.map(Side.init)
        primary = sides.first { $0.region.edge == description?.sidebar }
        secondary = sides.first { $0.region.edge != description?.sidebar }
        top = Self.bar(in: layout, edge: .top)
        bottom = Self.bar(in: layout, edge: .bottom)
    }

    // MARK: - Actions - Measuring

    /// The plan measured by `core`: how narrow its page and sides may stand.
    @MainActor func measured(by core: CrestCore) -> BrowserLayoutPlan {
        var plan = self
        plan.primary?.split(by: core)
        plan.secondary?.split(by: core)
        plan.layoutMeasures = try? core.query(
            MeasureLayout(layout: layout, columnGap: Double(BrowserLayoutGrid.spacedGap)))
        return plan
    }

    // MARK: - Actions - Placing

    /// The plan as `placement` stands it in the window: what hides, how deep
    /// each edge stands and what it holds there, a one-row bar's row in two
    /// where the window is too narrow for it, and what a top bar holds in the
    /// window's corner or takes from the sidebar while it hides. Without one,
    /// before the window has a size, nothing hides and each keeps its own.
    @MainActor func placed(_ placement: WindowPlacement?) -> BrowserLayoutPlan {
        guard let placement else { return self }
        var plan = self
        plan.placement = placement
        for edge in placement.edges {
            if plan.primary?.region.edge == edge.edge { plan.primary?.place(as: edge) }
            if plan.secondary?.region.edge == edge.edge { plan.secondary?.place(as: edge) }
            if plan.top?.region.edge == edge.edge { plan.top?.placement = edge }
            if plan.bottom?.region.edge == edge.edge { plan.bottom?.placement = edge }
        }
        return plan
    }

    /// How the component `id` sizes where `facts` say it draws, as the core
    /// placed the window. Nil where the core stood it any other way, as while
    /// its side is on its way to another width, and for the pinned tabs, as
    /// how far they reach is each Space's own.
    func sizing(of id: UUID, by facts: LayoutSizingFacts) -> LayoutPieceSizing? {
        placement?.sizings.first { $0.componentID == id && $0.facts == facts }?.sizing
    }

    /// Whether the sidebar lends the window's buttons to a top bar while it
    /// is hidden.
    private var lendsWindowButtons: Bool {
        primary?.lends.contains { $0.kind == .windowButtons } ?? false
    }

    // MARK: - Actions - Window

    /// What the bars and the side across from the sidebar take from the
    /// page. A bar that hides until pointed at takes none of it, and takes
    /// presses only along the edge until it shows, as `isRevealed` says. One
    /// that shows below the system's title bar stands `clearance` from its edge.
    @MainActor func stageInsets(
        isRevealed: (LayoutEdge) -> Bool, clearance: (LayoutEdge) -> CGFloat
    ) -> BrowserShellStageInsets {
        let secondaryHides = secondary?.hides ?? false
        let showsSecondary = secondary.map { isRevealed($0.region.edge) } ?? false
        return BrowserShellStageInsets(
            top: pageDepth(of: top),
            bottom: pageDepth(of: bottom),
            secondaryWidth: secondaryWidth,
            secondaryFloats: secondaryHides,
            secondaryReach: secondaryHides && !showsSecondary ? Self.revealStrip : nil,
            topReach: top.map { reach(of: $0, isRevealed: isRevealed, clearance: clearance) } ?? 0,
            bottomReach: bottom.map { $0.reach(revealed: isRevealed($0.region.edge)) } ?? 0,
            pageFloor: pageFloor,
            reach: stageReach,
            topLead: top?.leadWidth ?? 0,
            topLeadDepth: Self.barHeight(rows: 1))
    }

    /// How far presses reach `bar`, with the room the system covers over it
    /// while it shows.
    private func reach(
        of bar: Bar, isRevealed: (LayoutEdge) -> Bool, clearance: (LayoutEdge) -> CGFloat
    ) -> CGFloat {
        let shows = isRevealed(bar.region.edge)
        return bar.reach(revealed: shows) + (bar.hides && shows ? clearance(bar.region.edge) : 0)
    }

    /// How far the page's frame stands in from the window's edge along
    /// `bar`: the bar's depth, less the border the page draws inside its
    /// frame, so the page stands as far from the bar's last row as the
    /// window's edge does from its first, whatever the border.
    @MainActor private func pageDepth(of bar: Bar?) -> CGFloat {
        guard let bar, !bar.hides else { return 0 }
        let border = BrowserChromeAppearance.device(windowCornerRadius: nil)
            .pageInsets(docked: false, direction: .leftToRight).top
        return max(0, bar.height - border)
    }

    /// The narrowest a window keeps the page between its sides: the layout's
    /// floor, or wider where a bar across it needs more columns for what its
    /// rows keep in view. Until the person customizes their layout there is
    /// none, and a window goes as narrow as it always has.
    var pageFloor: CGFloat {
        guard layout.isCustomized else { return 0 }
        return CGFloat(measures?.pageFloor ?? Double(Self.minimumPageWidth))
    }

    /// The width of the side across from the sidebar: the width the layout
    /// gives it, or a wide side's least width when its rows need more.
    @MainActor var secondaryWidth: CGFloat {
        guard let secondary else { return 0 }
        return secondary.placedWidth ?? unplacedWidth(of: secondary, keeping: CGFloat(secondary.region.extent))
    }

    /// The sidebar's width in a window that keeps `width` for it: a rail's
    /// own, or the window's, though never narrower than its rows need.
    @MainActor func primaryWidth(keeping width: CGFloat) -> CGFloat {
        guard let primary else { return width }
        return primary.placedWidth ?? unplacedWidth(of: primary, keeping: width)
    }

    /// The columns the bars carry across the page: the sidebar's, in a
    /// window that keeps `sidebarWidth` for it, or a standard sidebar's
    /// where the sidebar is a rail or there is none.
    @MainActor func barGrid(sidebarWidth: CGFloat) -> BrowserLayoutGrid {
        placement.map { BrowserLayoutGrid($0.barGrid) } ?? unplacedBarGrid(sidebarWidth: sidebarWidth)
    }

    /// The narrowest a wide side draws with every row's pieces that never
    /// fold in view, each on its columns; narrower, it draws as a rail.
    func leastWideWidth(of side: Side) -> CGFloat {
        CGFloat(
            measures?.sides.first(where: { $0.edge == side.region.edge })?.leastWideWidth
                ?? Double(2 * BrowserLayoutGrid.inset))
    }

    /// `side` as it draws `width` wide: a wide side given too little room
    /// for its rows, as in full screen or a small window's editor, draws as
    /// a rail, so every piece stays in reach.
    func side(_ side: Side, drawn width: CGFloat) -> Side {
        side.isRail || width >= leastWideWidth(of: side) - 0.5 ? side : side.narrowed
    }

    /// The room round the blocks down `side`, `bands` saying in order which
    /// keep the room round themselves, as the core leaves it.
    @MainActor static func room(
        around bands: [Bool], down side: Side, reachesTop: Bool, gap: CGFloat, core: CrestCore?
    ) -> LayoutSideRoom {
        let query = MeasureSideRoom(
            bands: bands, inRail: side.isRail, reachesTop: reachesTop, startsWithRow: side.startsWithRow,
            gap: Double(gap))
        return (try? core?.query(query)) ?? LayoutSideRoom(top: 0, gaps: [], bottom: 0, clearsTitle: false)
    }

    /// The narrowest a person drags a wide side: as narrow as keeps every
    /// piece of its widest row on its columns, room that holds nothing
    /// aside.
    func dragFloor(of side: Side) -> CGFloat {
        CGFloat(
            measures?.sides.first(where: { $0.edge == side.region.edge })?.dragFloor ?? Double(leastWideWidth(of: side))
        )
    }

    /// Whether a page's prompts ask from `piece`, as the core places the
    /// window: a Site Controls piece of its own where it shows, else the
    /// address field, else a Site Controls piece wherever it stands. None
    /// does where the layout has neither, so each page asks for itself, nor
    /// before the core places the window, as in the editor.
    func asksFrom(_ piece: LayoutPiece) -> Bool {
        piece.id == siteRoute
    }

    /// Whether `piece` turns into the Library's search while the Library is
    /// open, as the core places the window.
    func turnsIntoLibrarySearch(_ piece: LayoutPiece) -> Bool {
        piece.id == placement?.librarySearch
    }

    /// Whether new files pile on `piece`, as the core places the window.
    func carriesNewFiles(_ piece: LayoutPiece) -> Bool {
        piece.id == newFilesCarrier
    }

    /// Whether the address field stands on screen as a field: in a bar or a
    /// wide side that shows, the sidebar's while `sidebarShown`, or a corner
    /// of its own.
    @MainActor func showsAddressField(sidebarShown: Bool) -> Bool {
        let bars = [top, bottom].compactMap { $0 }.filter { !$0.isConcealed }.map(\.region.items)
        let sides = [sidebarShown ? primary : nil, secondary].compactMap { $0 }.filter { !$0.isRail && !$0.isConcealed }
        let corners = layout.corners.filter(\.owner.holdsPieces).map(\.items)
        return (bars + sides.map(\.region.items) + corners).contains { items in
            items.contains { Self.pieces(in: $0).contains { $0.kind == .addressField } }
        }
    }

    /// Whether the sidebar's card carries the window's buttons as it slides,
    /// which wait off it until it lands. A sidebar that lends them to a top
    /// bar while it hides leaves them where they stand instead, in the
    /// window's corner either way.
    var sidebarCarriesWindowControls: Bool {
        (primary?.holdsWindowButtons ?? false) && !lendsWindowButtons
    }

    /// Whether a page's prompts ask in the sidebar: where the piece they
    /// ask from stands in it.
    var sidebarHoldsSiteRoute: Bool {
        guard let primary, let siteRoute else { return false }
        return primary.region.items.flatMap(Self.pieces).contains { $0.includes(siteRoute) }
    }

    /// Whether the layout places `part` anywhere, a button the address field
    /// holds among them.
    func places(_ part: BrowserLayoutPart) -> Bool {
        let items = layout.regions.flatMap(\.items) + layout.corners.flatMap(\.items)
        return items.contains { item in
            Self.pieces(in: item).contains { piece in
                piece.part == part || piece.buttons.contains { $0.part == part }
                    || heldButtons(of: piece).contains { $0.part == part }
            }
        }
    }

    // MARK: - Actions - Symbols

    /// The symbol a piece that is `part` draws: the one the core gives it for a
    /// side on the window's right while the side it shows and hides stands
    /// there, so it points at that side, and its own symbol otherwise.
    func symbol(of part: BrowserLayoutPart) -> String {
        primary?.region.edge.seen == .trailing ? part.command?.button?.trailingSymbol ?? part.symbol : part.symbol
    }

    // MARK: - Actions - Library

    /// Whether the Library opens as a sidebar of its own over the page:
    /// where no wide side holds the Space's pieces for it to cover.
    var libraryStandsAlone: Bool {
        primary?.mountsPager != true
    }
    // MARK: - Actions - Held Buttons

    /// The buttons `field` holds, in order, as the core names them, with
    /// the Site Controls it asks from at its end where it names none.
    nonisolated func heldButtons(of field: LayoutPiece) -> [LayoutHeldButton] {
        let asking = field.id == siteRoute ? placement?.askingSiteControls.map { [$0] } ?? [] : []
        return (field.holds ?? []) + asking
    }
}

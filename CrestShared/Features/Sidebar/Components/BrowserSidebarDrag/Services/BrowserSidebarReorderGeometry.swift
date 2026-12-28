import CoreGraphics
import Foundation

/// Resting measurements for one window; registrations retain their view owner.
///
/// Every view registers here directly. While a lift is in flight what was
/// registered holds still, since the lift moves the rows around it: what a
/// view measures meanwhile waits until the lift ends, and only a row, mark,
/// run or zone new to the registry takes its place at once.
///
/// Rows and cards are kept per Space. The Spaces of a group show the pinned
/// tabs they share under the same IDs, and the pager keeps the pages beside
/// the shown one alive, so a Sub-Space's page measuring a shared pin must not
/// take the place of the shown Space's tile.
@MainActor
final class BrowserSidebarReorderGeometry {
    // MARK: - Types

    struct RegisteredRow: Equatable {
        let owner: UUID
        var row: BrowserSidebarReorderRow
        let scrollRegionID: UUID?
        var isContentRelative = false
    }

    struct RegisteredZone {
        var zone: BrowserSidebarReorderZone
        let sidebarViewportID: UUID?
        let scrollRegionID: UUID?
        var isContentRelative = false
    }

    struct RegisteredSelectionTarget {
        let itemID: BrowserSelectionItemID
        let space: BrowserSpaceRuntimeAssignment
        var frame: CGRect
        let sidebarViewportID: UUID?
        let scrollRegionID: UUID?
        var isContentRelative = false
    }

    /// The place of a row's own control, such as its close button, whose press
    /// is the control's and never picks the row.
    struct SelectionControl: Equatable, Sendable {
        let space: BrowserSpaceRuntimeAssignment
        let frame: CGRect
        let sidebarViewportID: UUID?
        let scrollRegionID: UUID?
        let isContentRelative: Bool
    }

    /// A run of tab rows of one height, or of cards of one size, that a list
    /// lays out itself, giving each one's exact geometry and hit target without
    /// a geometry observer per row or registration churn while scrolling.
    struct VirtualRowRun {
        let id: UUID
        let space: BrowserSpaceRuntimeAssignment
        let section: BrowserSidebarReorderSection
        let scrollRegionID: UUID?
        var frame: CGRect
        var rowStride: CGFloat
        var itemIDs: [BrowserSidebarReorderItemID]
        var itemIndexByID: [BrowserSidebarReorderItemID: Int]
        var visibleIndices: Range<Int>
        /// How the run's rows give way, or nil for as their section's do.
        var arrangement: CarryArrangement? = nil
        /// The measures of the run's cards, which stand side by side in lines
        /// that wrap down or in one line across,
        /// or nil for rows, one under the other.
        var tiles: CarryTiles? = nil
        /// The tabs of each split the run holds, which share its card.
        var splitTabs: [BrowserSidebarReorderItemID: [BrowserSidebarReorderItemID]] = [:]
        /// Whether a line of cards reads from the right.
        var readsRightToLeft = false

        /// How many rows stand side by side.
        private var columnCount: Int { tiles?.columnCount(of: itemIDs.count) ?? 1 }
        /// How far a row stands from the one beside it.
        private var columnStride: CGFloat {
            let spacing = CGFloat(tiles?.tileSpacing ?? 0)
            return (frame.width + spacing) / CGFloat(columnCount)
        }

        /// How large each row is.
        var rowSize: CGSize {
            guard let tiles else { return CGSize(width: frame.width, height: rowStride) }
            return CGSize(width: columnStride - CGFloat(tiles.tileSpacing), height: CGFloat(tiles.tileHeight))
        }

        func row(at index: Int) -> BrowserSidebarReorderRow {
            BrowserSidebarReorderRow(
                id: itemIDs[index], space: space, section: section, frame: rowFrame(at: index),
                parentItemID: nil, arrangement: arrangement)
        }

        /// The tabs of the split at `index`, side by side across its card, in
        /// the order they read; none for any other row.
        func splitRows(at index: Int) -> [BrowserSidebarReorderRow] {
            guard let tabs = splitTabs[itemIDs[index]], !tabs.isEmpty else { return [] }
            let card = rowFrame(at: index)
            let width = card.width / CGFloat(tabs.count)
            return tabs.enumerated().map { place, id in
                BrowserSidebarReorderRow(
                    id: id, space: space, section: section,
                    frame: CGRect(
                        x: leading(CGFloat(place) * width, wide: width, in: card), y: card.minY, width: width,
                        height: card.height),
                    parentItemID: itemIDs[index], arrangement: arrangement)
            }
        }

        /// Which row stands at `point`, a point the run covers, or nil for the
        /// room between two cards and past the last.
        func index(at point: CGPoint) -> Int? {
            let line = Int(floor((point.y - frame.minY) / rowStride))
            guard tiles != nil else { return itemIDs.indices.contains(line) ? line : nil }
            let across = readsRightToLeft ? frame.maxX - point.x : point.x - frame.minX
            let column = Int(floor(across / columnStride))
            guard line >= 0, (0..<columnCount).contains(column) else { return nil }
            let index = line * columnCount + column
            guard itemIDs.indices.contains(index), rowFrame(at: index).contains(point) else { return nil }
            return index
        }

        private func rowFrame(at index: Int) -> CGRect {
            let size = rowSize
            return CGRect(
                x: leading(CGFloat(index % columnCount) * columnStride, wide: size.width, in: frame),
                y: frame.minY + CGFloat(index / columnCount) * rowStride, width: size.width, height: size.height)
        }

        /// Where what stands `offset` from the leading edge of `bounds`, `width`
        /// wide, starts.
        private func leading(_ offset: CGFloat, wide width: CGFloat, in bounds: CGRect) -> CGFloat {
            readsRightToLeft ? bounds.maxX - offset - width : bounds.minX + offset
        }
    }

    /// What a view measured while a lift held its registration still, and
    /// when, among the others held.
    struct HeldRow {
        let order: Int
        let registration: RegisteredRow
    }

    /// A line drawn among a strip's rows, scrolling with them in the region
    /// `scrollRegionID` names.
    struct RegisteredMark {
        var mark: CarryMark
        let scrollRegionID: UUID?
    }

    struct SplitCard {
        let owner: UUID
        let space: BrowserSpaceRuntimeAssignment
        let frame: CGRect
    }

    /// The part of the window a list covers while it stands over others, as an
    /// open tab group does over its Space's lists.
    private struct Cover {
        let scrollRegionID: UUID
        let frame: CGRect
    }

    /// One Space's registration of an item: a row, or the card showing a tab.
    struct Key<ID: Hashable>: Hashable {
        let id: ID
        let space: BrowserSpaceRuntimeAssignment
    }

    // MARK: - Static Variables

    /// Rows within this vertical distance share a selection line.
    static let selectionLineTolerance: CGFloat = 2

    /// The measures the sidebar draws its rows by, which the core aims with.
    private static let metrics = CarryMetrics(
        rowHeight: CrestLayout.sidebarRowHeight, folderIndent: BrowserFolderLayout.contentIndent,
        previewRowHeight: BrowserTabDragPreviewLayout.rowSize.height,
        partsReach: Double(DesignLayout.sidebarDropPartsReach), partLength: Double(DesignLayout.sidebarDropPartLength),
        floatingPartSize: Double(DesignLayout.sidebarFloatingDropPartSize), floatingGap: CrestSpacing.small)

    // MARK: - Variables

    /// Advances with every change to the rows, so what is worked out from
    /// them can be kept until they change.
    private var rowsRevision = 0
    /// Each Space's rows, by item.
    private var rows: [BrowserSpaceRuntimeAssignment: [BrowserSidebarReorderItemID: RegisteredRow]] = [:]
    {
        didSet { rowsRevision &+= 1 }
    }
    /// Registrations a later one replaced while their view was still on
    /// screen, by item and view. A row that moves between lists is two views
    /// for a moment, and the departing one can measure itself again during its
    /// exit, after the arriving one did; when it leaves, the item falls back to
    /// the view that stays instead of losing its frame.
    private var replacedRows: [Key<BrowserSidebarReorderItemID>: [UUID: RegisteredRow]] = [:]
    /// The Space each view measured its row in, so a view whose Space changes
    /// profile takes its registration along rather than leaving it behind.
    private var rowSpaces: [UUID: BrowserSpaceRuntimeAssignment] = [:]
    private var zones: [UUID: RegisteredZone] = [:]
    private var selectionTargets: [UUID: RegisteredSelectionTarget] = [:]
    private var selectionControls: [UUID: SelectionControl] = [:]
    /// Per-tab selection overrides when a tab row is disabled for selection
    /// (for example while renaming), keyed by registering view owner so a
    /// departing view never clears a surviving view's disabled state.
    private var disabledSelectionRows: [BrowserSpaceRuntimeAssignment: [BrowserSidebarReorderItemID: Set<UUID>]] = [:]
    /// Runs of tab rows of one height, keyed by Space and run ID.
    private var virtualRuns: [BrowserSpaceRuntimeAssignment: [UUID: VirtualRowRun]] = [:]
    private var cachedFrozenRows:
        (space: BrowserSpaceRuntimeAssignment, revision: Int, rows: [BrowserSidebarReorderItemID: RegisteredRow])?
    /// Where each scroll viewport shows its rows, the part of them a click can
    /// reach.
    private(set) var scrollRegions: [UUID: CGRect] = [:]
    /// What a list standing over the others covers, or nil while none does.
    private var cover: Cover?
    /// The live global origin of each scrolling list's content coordinate space.
    private var scrollContentOrigins: [UUID: CGPoint] = [:]
    /// On-demand live content-origin readers backed by the host scroll view,
    /// avoiding per-scroll-frame dictionary writes during smooth scrolling.
    private var scrollContentOriginProviders: [UUID: @MainActor () -> CGPoint?] = [:]
    /// Scroll content origins snapshotted while a lift is in flight, shifted
    /// uniformly by `scrollableContentDidMove(in:by:)`; nil at rest.
    private var frozenScrollContentOrigins: [UUID: CGPoint]?
    /// Where each Space's list last laid out its line of cards, in the list's
    /// own content.
    private(set) var deckFrames: [BrowserSpaceRuntimeAssignment: CGRect] = [:]
    private var sidebarViewports: [UUID: CGRect] = [:]
    /// Where each page lays out its Space's sidebar, by page.
    private var columns: [UUID: (space: BrowserSpaceRuntimeAssignment, frame: CGRect, sidebarViewportID: UUID?)] = [:]
    private var splitCards: [Key<UUID>: SplitCard] = [:]
    /// Every row as the core reads it, worked out again only once the rows
    /// change.
    private var carriedRows: (revision: Int, rows: [CarryRow])?
    /// What the views of registered rows and zones measured while a lift held
    /// their registrations still, by view, until the lift ends.
    private var heldRows: [UUID: HeldRow] = [:]
    private var heldRowCount = 0
    private var heldZones: [UUID: RegisteredZone] = [:]
    private var heldVirtualRuns: [UUID: VirtualRowRun] = [:]
    /// The lines drawn among a strip's rows, by key, and what they measured
    /// while a lift held them still.
    private var marks: [UUID: RegisteredMark] = [:]
    private var heldMarks: [UUID: RegisteredMark] = [:]
    /// The edge of the window each holder of rows stands along, by holder,
    /// nil for the window's sidebar.
    private var holderEdges: [UUID?: LayoutEdge] = [:]
    /// Where the window shows what a lift floats over, once measured.
    private var bounds: CGRect?
    /// Told when what a lift in flight aims over moves: with true as its
    /// content scrolls or a list that covered it goes, and with false as it
    /// shows through another viewport or leaves with one.
    var didMoveUnderLift: (@MainActor (_ contentMoved: Bool) -> Void)?

    /// Whether a lift is in flight, which holds what was registered still.
    private var isHolding: Bool { frozenScrollContentOrigins != nil }

    /// Whether a list on screen shows its tabs as cards.
    var holdsCards: Bool {
        zones.values.contains { $0.zone.arrangement?.holdsCards == true }
    }

    /// Whether one list stands over the others, as an open tab group does.
    var isCovered: Bool { cover != nil }

    /// The scroll viewports a lift can reach: all of them, or, while one list
    /// covers others, that list and what it leaves clear.
    var reachableScrollRegions: [CGRect] {
        scrollRegions.filter { isReachable($0.value, in: $0.key) }.map(\.value)
    }

    /// All registered zones resolved into global coordinates.
    private var resolvedZones: [RegisteredZone] {
        zones.values.map(resolved)
    }

    // MARK: - Actions - Holding still

    /// Holds what was registered still as a lift begins: rows stay frozen in
    /// global space unless `scrollableContentDidMove` advances them.
    func hold() {
        var snapshot = scrollContentOrigins
        for (id, provider) in scrollContentOriginProviders {
            if let live = provider() {
                snapshot[id] = live
            }
        }
        frozenScrollContentOrigins = snapshot
        cachedFrozenRows = nil
        rowsRevision &+= 1
    }

    /// Lets go as a lift ends, and registers what views measured while it
    /// held them still. A drop that leaves a row where the lift's gap already
    /// moved it never moves that row again, so without this the row would
    /// keep the frame it had before the lift, and the next drag would aim a
    /// slot off. They register in the order the views reported them, as they
    /// would have without the lift, so of two views of one item the later one
    /// is in use.
    func letGo() {
        frozenScrollContentOrigins = nil
        cachedFrozenRows = nil
        rowsRevision &+= 1
        let rows = heldRows.values.sorted { $0.order < $1.order }.map(\.registration)
        let zones = heldZones
        let runs = heldVirtualRuns
        let marks = heldMarks
        heldRows = [:]
        heldZones = [:]
        heldVirtualRuns = [:]
        heldMarks = [:]
        for (key, held) in marks { self.marks[key] = held }
        for held in rows { place(held) }
        for (id, held) in zones { self.zones[id] = held }
        for held in runs.values { register(virtualRun: held) }
    }

    // MARK: - Actions - Rows

    /// `space`'s registration of the item, resolved into global coordinates:
    /// where the run that lays it out puts it, or else the row a view
    /// measured. A run lays out what its list shows now, while a view can
    /// keep a row it no longer shows, such as a split's cell a list keeps for
    /// reuse after the split came apart, and with it a frame where the item
    /// no longer lies.
    func row(_ id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> RegisteredRow? {
        if let row = runRow(id, in: space) { return row }
        return rows[space]?[id].map(resolved)
    }

    /// Where the run of `space` that lays out the item puts it, resolved into
    /// global coordinates: a run that scrolls in the region `scrollRegionID`
    /// names, or any for nil.
    private func runRow(
        _ id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment, scrollRegionID: UUID? = nil
    ) -> RegisteredRow? {
        guard let spaceRuns = virtualRuns[space] else { return nil }
        for run in spaceRuns.values where scrollRegionID == nil || run.scrollRegionID == scrollRegionID {
            if let index = run.itemIndexByID[id] {
                return resolved(
                    RegisteredRow(
                        owner: run.id,
                        row: run.row(at: index),
                        scrollRegionID: run.scrollRegionID,
                        isContentRelative: true
                    )
                )
            }
        }
        return nil
    }

    /// `space`'s rows, by item, resolved into global coordinates: a run's
    /// for each item a run lays out, as `row(_:in:)` takes, and the rows
    /// views measured for the rest.
    func rows(in space: BrowserSpaceRuntimeAssignment) -> [BrowserSidebarReorderItemID: RegisteredRow] {
        if frozenScrollContentOrigins != nil,
            let cached = cachedFrozenRows,
            cached.space == space,
            cached.revision == rowsRevision
        {
            return cached.rows
        }
        var result = (rows[space] ?? [:]).mapValues(resolved)
        if let spaceRuns = virtualRuns[space] {
            for run in spaceRuns.values where run.rowStride > 0 && !run.frame.isEmpty {
                // A view's row for an item the run lays out is one it no
                // longer shows.
                for id in run.itemIDs { result[id] = nil }
                let range = run.visibleIndices.clamped(to: 0..<run.itemIDs.count)
                for index in range {
                    let id = run.itemIDs[index]
                    result[id] = resolved(
                        RegisteredRow(
                            owner: run.id,
                            row: run.row(at: index),
                            scrollRegionID: run.scrollRegionID,
                            isContentRelative: true
                        )
                    )
                }
            }
        }
        if frozenScrollContentOrigins != nil {
            cachedFrozenRows = (space, rowsRevision, result)
        }
        return result
    }

    /// Where the item's row lies in `space`, or nil while none is laid out.
    func frame(ofRow id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> CGRect? {
        row(id, in: space)?.row.frame
    }

    /// Where the row of `item` in `space` is now, while it scrolls in the
    /// region `scrollRegionID` names, or stands above the list as a pinned
    /// tile for nil; nil while no row of it is laid out there. Two lists can
    /// show the same Space, as one under a page and a card over the page do,
    /// and each finds its own row.
    func frame(
        ofRow id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment, scrollRegionID: UUID?
    ) -> CGRect? {
        guard let registered = row(id, in: space) else { return nil }
        guard registered.scrollRegionID != scrollRegionID else { return registered.row.frame }
        if let scrollRegionID, let row = runRow(id, in: space, scrollRegionID: scrollRegionID) { return row.row.frame }
        return replacedRows[Key(id: id, space: space)]?.values
            .first { $0.scrollRegionID == scrollRegionID }
            .map { resolved($0).row.frame }
    }

    /// Every row `space`'s page lays out, nested ones too, where it rests.
    func restingRows(in space: BrowserSpaceRuntimeAssignment) -> [BrowserSidebarReorderRow] {
        rows(in: space).values.map(\.row)
    }

    /// Registers what `owner` measured of its row, and returns the row in
    /// global coordinates. A row that slides aside for a lift holds still; one
    /// a lazy list reveals during it registers at once.
    @discardableResult
    func register(
        row: BrowserSidebarReorderRow, owner: UUID, scrollRegionID: UUID? = nil, isContentRelative: Bool = false
    ) -> BrowserSidebarReorderRow {
        let measured = RegisteredRow(
            owner: owner, row: row, scrollRegionID: scrollRegionID, isContentRelative: isContentRelative)
        let global = resolved(measured).row
        if isHolding, self.row(row.id, in: row.space) != nil {
            heldRowCount &+= 1
            heldRows[owner] = HeldRow(order: heldRowCount, registration: measured)
        } else {
            place(measured)
        }
        return global
    }

    /// Puts `measured` in use for its item, keeping the registration it
    /// replaces for as long as that one's view stays.
    private func place(_ measured: RegisteredRow) {
        let (owner, row) = (measured.owner, measured.row)
        if let previous = rowSpaces[owner], previous != row.space { removeRow(row.id, owner: owner) }
        rowSpaces[owner] = row.space
        let key = Key(id: row.id, space: row.space)
        if let current = rows[row.space]?[row.id] {
            if current == measured { return }
            if current.owner != owner { replacedRows[key, default: [:]][current.owner] = current }
        }
        replacedRows[key]?[owner] = nil
        rows[row.space, default: [:]][row.id] = measured
    }

    func register(scrollContentOrigin origin: CGPoint, for id: UUID) {
        scrollContentOrigins[id] = origin
    }

    func register(scrollContentOriginProvider provider: (@MainActor () -> CGPoint?)?, for id: UUID) {
        scrollContentOriginProviders[id] = provider
    }

    /// Forgets `owner`'s registration of the item. When it was the one in
    /// use, the item keeps the registration of a view still showing it in
    /// the same Space, if any.
    func removeRow(_ id: BrowserSidebarReorderItemID, owner: UUID) {
        heldRows[owner] = nil
        guard let space = rowSpaces.removeValue(forKey: owner) else { return }
        let key = Key(id: id, space: space)
        defer { if replacedRows[key]?.isEmpty == true { replacedRows[key] = nil } }
        guard rows[space]?[id]?.owner == owner else {
            replacedRows[key]?[owner] = nil
            return
        }
        if let remaining = replacedRows[key]?.first?.value {
            replacedRows[key]?[remaining.owner] = nil
            rows[space]?[id] = remaining
        } else {
            rows[space]?[id] = nil
            if rows[space]?.isEmpty == true { rows[space] = nil }
        }
    }

    /// Registers where a list lays `run` out. A lift holds a registered run
    /// where it lies, and follows only which of its rows are in view.
    func register(virtualRun run: VirtualRowRun) {
        guard !isHolding || virtualRuns[run.space]?[run.id] == nil else {
            heldVirtualRuns[run.id] = run
            updateVirtualRunVisibleIndices(run.visibleIndices, for: run.id, in: run.space)
            return
        }
        heldVirtualRuns[run.id] = nil
        virtualRuns[run.space, default: [:]][run.id] = run
        rowsRevision &+= 1
    }

    private func updateVirtualRunVisibleIndices(
        _ visibleIndices: Range<Int>,
        for id: UUID,
        in space: BrowserSpaceRuntimeAssignment
    ) {
        guard virtualRuns[space]?[id]?.visibleIndices != visibleIndices else { return }
        virtualRuns[space]?[id]?.visibleIndices = visibleIndices
        rowsRevision &+= 1
    }

    func removeVirtualRun(for id: UUID, in space: BrowserSpaceRuntimeAssignment) {
        heldVirtualRuns[id] = nil
        virtualRuns[space]?[id] = nil
        if virtualRuns[space]?.isEmpty == true { virtualRuns[space] = nil }
        rowsRevision &+= 1
    }

    func registeredRows(in space: BrowserSpaceRuntimeAssignment) -> [BrowserSidebarReorderRow] {
        placedRows(in: space) { $0.visibleIndices.clamped(to: $0.itemIDs.indices) }
    }

    /// Range selection includes offscreen rows of expanded lists.
    func selectionRows(in space: BrowserSpaceRuntimeAssignment) -> [BrowserSidebarReorderRow] {
        placedRows(in: space, of: \.itemIDs.indices).sorted {
            if $0.usesGridOrdering != $1.usesGridOrdering { return $0.usesGridOrdering }
            if abs($0.frame.minY - $1.frame.minY) > Self.selectionLineTolerance {
                return $0.frame.minY < $1.frame.minY
            }
            return $0.frame.minX < $1.frame.minX
        }
    }

    /// The rows of `space` that stand in no other row, where they lie now:
    /// those views measured, and the ones `indices` picks of each run.
    private func placedRows(
        in space: BrowserSpaceRuntimeAssignment, of indices: (VirtualRowRun) -> Range<Int>
    ) -> [BrowserSidebarReorderRow] {
        var result = (rows[space] ?? [:]).values.map { resolved($0).row }.filter { $0.parentItemID == nil }
        for run in (virtualRuns[space] ?? [:]).values where run.rowStride > 0 && !run.frame.isEmpty {
            let offset = contentOrigin(for: run.scrollRegionID, isContentRelative: true)
            result += indices(run).map { index in
                let row = run.row(at: index)
                return offset == .zero ? row : row.placed(at: row.frame.offsetBy(dx: offset.x, dy: offset.y))
            }
        }
        return result
    }

    // MARK: - Actions - Zones and marks

    /// Registers what a zone measured. A zone holds still while a lift moves
    /// the rows around it, except one that opens for the tab carried, which
    /// takes the place as it grows: a line of pins, or the pinned section of a
    /// Space with none.
    func register(
        zone: BrowserSidebarReorderZone, for id: UUID, sidebarViewportID: UUID? = nil, scrollRegionID: UUID? = nil,
        isContentRelative: Bool = false
    ) {
        let measured = RegisteredZone(
            zone: zone, sidebarViewportID: sidebarViewportID, scrollRegionID: scrollRegionID,
            isContentRelative: isContentRelative)
        let grows = zone.pinnedArrangement.opensPlace || zone.opensForLift
        if isHolding, !grows, zones[id] != nil {
            heldZones[id] = measured
        } else {
            zones[id] = measured
        }
    }

    func register(sidebarViewport frame: CGRect, for id: UUID) { sidebarViewports[id] = frame }

    func removeSidebarViewport(for id: UUID) {
        sidebarViewports[id] = nil
        zones = zones.filter { $0.value.sidebarViewportID != id }
        heldZones = heldZones.filter { $0.value.sidebarViewportID != id }
        selectionControls = selectionControls.filter { $0.value.sidebarViewportID != id }
    }

    func removeZone(for id: UUID) {
        zones[id] = nil
        heldZones[id] = nil
    }

    /// Registers `mark`, a line drawn among a strip's rows that scroll in
    /// the region `scrollRegionID` names, which holds still while a lift
    /// moves the rows around it.
    func register(mark: CarryMark, scrollRegionID: UUID?) {
        let measured = RegisteredMark(mark: mark, scrollRegionID: scrollRegionID)
        if isHolding, marks[mark.key] != nil {
            heldMarks[mark.key] = measured
        } else {
            heldMarks[mark.key] = nil
            marks[mark.key] = measured
        }
    }

    func removeMark(_ key: UUID) {
        marks[key] = nil
        heldMarks[key] = nil
    }

    /// Registers the edge of the window the holder `id` stands along, nil
    /// for the window's sidebar, from which the parts of its rows too short
    /// for them float in.
    func register(holder id: UUID?, edge: LayoutEdge) { holderEdges[id] = edge }

    func removeHolder(_ id: UUID) { holderEdges[id] = nil }

    /// Registers where the window shows what a lift floats over, which the
    /// parts floated out of a row stay within.
    func register(bounds: CGRect) { self.bounds = bounds }

    // MARK: - Actions - Finding a pressed row

    func register(
        selectionTarget itemID: BrowserSelectionItemID,
        in space: BrowserSpaceRuntimeAssignment,
        frame: CGRect,
        for id: UUID,
        sidebarViewportID: UUID? = nil,
        scrollRegionID: UUID? = nil,
        isContentRelative: Bool = false
    ) {
        selectionTargets[id] = RegisteredSelectionTarget(
            itemID: itemID,
            space: space,
            frame: frame,
            sidebarViewportID: sidebarViewportID,
            scrollRegionID: scrollRegionID,
            isContentRelative: isContentRelative
        )
    }

    func removeSelectionTarget(for id: UUID) {
        selectionTargets[id] = nil
    }

    func updateSelectionControl(_ control: SelectionControl?, for owner: UUID) {
        selectionControls[owner] = control
    }

    func containsSelectionControl(at point: CGPoint, in space: BrowserSpaceRuntimeAssignment) -> Bool {
        selectionControls.values.contains { control in
            control.space == space
                && visibleGlobalFrame(
                    control.frame, scrollRegionID: control.scrollRegionID, sidebarViewportID: control.sidebarViewportID,
                    isContentRelative: control.isContentRelative
                )?.contains(point) == true
        }
    }

    func setRowSelectionDisabled(
        _ disabled: Bool,
        for itemID: BrowserSidebarReorderItemID,
        in space: BrowserSpaceRuntimeAssignment,
        owner: UUID
    ) {
        if disabled {
            disabledSelectionRows[space, default: [:]][itemID, default: []].insert(owner)
        } else {
            disabledSelectionRows[space]?[itemID]?.remove(owner)
            if disabledSelectionRows[space]?[itemID]?.isEmpty == true {
                disabledSelectionRows[space]?[itemID] = nil
            }
            if disabledSelectionRows[space]?.isEmpty == true {
                disabledSelectionRows[space] = nil
            }
        }
    }

    /// What a press at `globalPoint` selects in `space`: in the list that
    /// scrolls in the region `scrollRegionID` names, where another can show the
    /// same Space under it, or anywhere for nil.
    func selectionItem(
        at globalPoint: CGPoint,
        in space: BrowserSpaceRuntimeAssignment,
        scrollRegionID: UUID? = nil
    ) -> BrowserSelectionItemID? {
        var best: (itemID: BrowserSelectionItemID, area: CGFloat)?
        for target in selectionTargets.values where target.space == space {
            guard !target.frame.isEmpty, scrollRegionID == nil || target.scrollRegionID == scrollRegionID
            else { continue }
            guard
                let visibleFrame = visibleGlobalFrame(
                    target.frame,
                    scrollRegionID: target.scrollRegionID,
                    sidebarViewportID: target.sidebarViewportID,
                    isContentRelative: target.isContentRelative
                ), visibleFrame.contains(globalPoint)
            else { continue }
            let area = target.frame.width * target.frame.height
            if best == nil || area < best!.area {
                best = (target.itemID, area)
            }
        }
        if let hit = tabRow(at: globalPoint, in: space, scrollRegionID: scrollRegionID, skipsDisabled: true),
            hit.area < best?.area ?? .infinity
        {
            return .tab(hit.tabID)
        }
        return best?.itemID
    }

    func auxiliaryClickTabID(
        at globalPoint: CGPoint,
        in space: BrowserSpaceRuntimeAssignment
    ) -> UUID? {
        tabRow(at: globalPoint, in: space, skipsDisabled: false)?.tabID
    }

    /// The smallest tab row a list shows at `globalPoint`, and its area,
    /// passing over the rows whose selection is disabled when `skipsDisabled`,
    /// and over any other list's than the one `scrollRegionID` names.
    private func tabRow(
        at globalPoint: CGPoint, in space: BrowserSpaceRuntimeAssignment, scrollRegionID: UUID? = nil,
        skipsDisabled: Bool
    ) -> (tabID: UUID, area: CGFloat)? {
        var best: (tabID: UUID, area: CGFloat)?
        let disabled = skipsDisabled ? disabledSelectionRows[space] : nil
        func offer(_ itemID: BrowserSidebarReorderItemID, area: CGFloat) {
            guard let tabID = itemID.tabID, disabled?[itemID]?.isEmpty != false, area < best?.area ?? .infinity
            else { return }
            best = (tabID, area)
        }
        for registration in measuredRows(in: space, scrollRegionID: scrollRegionID)
        where registration.isContentRelative {
            let frame = registration.row.frame
            guard !frame.isEmpty,
                visibleGlobalFrame(
                    frame, scrollRegionID: registration.scrollRegionID, sidebarViewportID: nil, isContentRelative: true
                )?.contains(globalPoint) == true
            else { continue }
            offer(registration.row.id, area: frame.width * frame.height)
        }
        for run in (virtualRuns[space] ?? [:]).values
        where run.rowStride > 0 && !run.frame.isEmpty
            && (scrollRegionID == nil || run.scrollRegionID == scrollRegionID)
        {
            guard
                visibleGlobalFrame(
                    run.frame, scrollRegionID: run.scrollRegionID, sidebarViewportID: nil, isContentRelative: true
                )?.contains(globalPoint) == true
            else { continue }
            let origin = liveContentOrigin(for: run.scrollRegionID, isContentRelative: true)
            guard let index = run.index(at: CGPoint(x: globalPoint.x - origin.x, y: globalPoint.y - origin.y))
            else { continue }
            offer(run.itemIDs[index], area: run.rowSize.width * run.rowSize.height)
        }
        return best
    }

    /// The rows views measured in `space`: those in use, or all of the list
    /// `scrollRegionID` names, whose rows give way as another list that shows
    /// the same Space measures its own.
    private func measuredRows(in space: BrowserSpaceRuntimeAssignment, scrollRegionID: UUID?) -> [RegisteredRow] {
        let inUse = Array((rows[space] ?? [:]).values)
        guard let scrollRegionID else { return inUse }
        let replaced = replacedRows.filter { $0.key.space == space }.flatMap { $0.value.values }
        return (inUse + replaced).filter { $0.scrollRegionID == scrollRegionID }
    }

    private func visibleGlobalFrame(
        _ frame: CGRect,
        scrollRegionID: UUID?,
        sidebarViewportID: UUID?,
        isContentRelative: Bool
    ) -> CGRect? {
        let offset = liveContentOrigin(
            for: scrollRegionID,
            isContentRelative: isContentRelative
        )
        var resolved = frame.offsetBy(dx: offset.x, dy: offset.y)
        if let regionID = scrollRegionID {
            guard let viewport = scrollRegions[regionID] else { return nil }
            resolved = resolved.intersection(viewport)
            guard !resolved.isNull, !resolved.isEmpty else { return nil }
        }
        if let viewportID = sidebarViewportID {
            guard let viewport = sidebarViewports[viewportID] else { return nil }
            resolved = resolved.intersection(viewport)
            guard !resolved.isNull, !resolved.isEmpty else { return nil }
        }
        return resolved
    }

    // MARK: - Actions - Scrolling

    func register(scrollRegionFrame frame: CGRect, for id: UUID) {
        scrollRegions[id] = frame
        if isHolding { didMoveUnderLift?(false) }
    }

    func register(deckFrame frame: CGRect, in space: BrowserSpaceRuntimeAssignment) {
        deckFrames[space] = frame
    }

    /// Has the list that scrolls in the region `id` cover `frame`, where a lift
    /// aims at nothing else until the region goes.
    func register(cover frame: CGRect, for id: UUID) {
        cover = Cover(scrollRegionID: id, frame: frame)
        if isHolding { didMoveUnderLift?(false) }
    }

    /// Forgets the scroll viewport `id` names, what scrolls in it and what it
    /// covered.
    func removeScrollRegion(for id: UUID) {
        scrollRegions[id] = nil
        let coveredOthers = cover?.scrollRegionID == id
        if coveredOthers { cover = nil }
        scrollContentOrigins[id] = nil
        scrollContentOriginProviders[id] = nil
        frozenScrollContentOrigins?[id] = nil
        var removedRows: [UUID] = []
        var removedReplacements: [UUID] = []
        rows = rows.compactMapValues { spaceRows in
            removedRows += spaceRows.values.filter { $0.scrollRegionID == id }.map(\.owner)
            let kept = spaceRows.filter { $0.value.scrollRegionID != id }
            return kept.isEmpty ? nil : kept
        }
        replacedRows = replacedRows.compactMapValues { views in
            removedReplacements += views.values.filter { $0.scrollRegionID == id }.map(\.owner)
            let kept = views.filter { $0.value.scrollRegionID != id }
            return kept.isEmpty ? nil : kept
        }
        for owner in removedRows + removedReplacements { rowSpaces[owner] = nil }
        zones = zones.filter { $0.value.scrollRegionID != id }
        marks = marks.filter { $0.value.scrollRegionID != id }
        heldMarks = heldMarks.filter { $0.value.scrollRegionID != id }
        selectionTargets = selectionTargets.filter { $0.value.scrollRegionID != id }
        selectionControls = selectionControls.filter { $0.value.scrollRegionID != id }
        heldRows = heldRows.filter { $0.value.registration.scrollRegionID != id }
        heldZones = heldZones.filter { $0.value.scrollRegionID != id }
        heldVirtualRuns = heldVirtualRuns.filter { $0.value.scrollRegionID != id }
        virtualRuns = virtualRuns.compactMapValues { spaceRuns in
            let kept = spaceRuns.filter { $0.value.scrollRegionID != id }
            return kept.isEmpty ? nil : kept
        }
        if isHolding { didMoveUnderLift?(coveredOthers) }
    }

    /// Moves what scrolls in the region `id` by `offset` while a lift holds
    /// it still, as a strip across scrolls sideways and a list down scrolls
    /// down.
    func scrollableContentDidMove(in id: UUID, by offset: CGSize) {
        guard isHolding, offset != .zero else { return }
        if let frozen = frozenScrollContentOrigins?[id] {
            frozenScrollContentOrigins?[id] = CGPoint(x: frozen.x + offset.width, y: frozen.y + offset.height)
            rowsRevision &+= 1
        }
        func moved(_ registration: RegisteredRow) -> RegisteredRow {
            guard !registration.isContentRelative else { return registration }
            var registration = registration
            registration.row = registration.row.placed(
                at: registration.row.frame.offsetBy(dx: offset.width, dy: offset.height))
            return registration
        }
        rows = rows.mapValues { spaceRows in
            spaceRows.mapValues { $0.scrollRegionID == id ? moved($0) : $0 }
        }
        replacedRows = replacedRows.mapValues { views in
            views.mapValues { $0.scrollRegionID == id ? moved($0) : $0 }
        }
        for key in Array(zones.keys)
        where zones[key]?.scrollRegionID == id && zones[key]?.isContentRelative == false {
            guard var registration = zones[key] else { continue }
            registration.zone.frame = registration.zone.frame.offsetBy(dx: offset.width, dy: offset.height)
            zones[key] = registration
        }
        for (key, registration) in marks where registration.scrollRegionID == id {
            marks[key]?.mark.frame = LayoutFrame(
                registration.mark.frame.rect.offsetBy(dx: offset.width, dy: offset.height))
        }
        didMoveUnderLift?(true)
    }

    // MARK: - Actions - Cards and lists

    func register(
        splitCardFrame frame: CGRect, for tabID: UUID, in space: BrowserSpaceRuntimeAssignment,
        owner: UUID
    ) {
        splitCards[Key(id: tabID, space: space)] = SplitCard(owner: owner, space: space, frame: frame)
    }

    func removeSplitCardFrame(for tabID: UUID, owner: UUID) {
        for key in splitCards.keys where key.id == tabID && splitCards[key]?.owner == owner {
            splitCards[key] = nil
        }
    }

    func restingZone(
        for section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment, inColumn frame: CGRect
    ) -> BrowserSidebarReorderZone? {
        let target = BrowserSidebarReorderZone.Target.section(section)
        let matching = resolvedZones.map(\.zone).filter { zone in
            zone.target == target && (zone.space == nil || zone.space == space)
        }
        // A section a layout lays outside the column, as pins in a bar, is
        // the Space's where the column has none of its own.
        let inColumn = matching.filter { $0.frame.maxX > frame.minX && $0.frame.minX < frame.maxX }
        return (inColumn.isEmpty ? matching : inColumn).min { $0.frame.height < $1.frame.height }
    }

    // MARK: - Actions - Carrying

    /// What the registry measured, as the core reads it to aim a lift.
    func scene() -> CarryScene {
        CarryScene(
            rows: reachableRows(),
            marks: marks.values.map(\.mark),
            zones: resolvedZones.filter { isReachable($0.zone.frame, in: $0.scrollRegionID) }.map {
                $0.zone.carryZone(scrollRegionID: $0.scrollRegionID, viewportID: $0.sidebarViewportID)
            },
            columns: columns.values.map {
                CarryColumn(spaceID: $0.space.spaceID, frame: LayoutFrame($0.frame), viewportID: $0.sidebarViewportID)
            },
            viewports: sidebarViewports.map { CarryClip(id: $0.key, frame: LayoutFrame($0.value)) },
            scrollRegions: scrollRegions.map { CarryClip(id: $0.key, frame: LayoutFrame($0.value)) },
            cards: splitCards.values.map { CarryCard(spaceID: $0.space.spaceID, frame: LayoutFrame($0.frame)) },
            holders: holderEdges.map { CarryHolder(id: $0.key, edge: $0.value) },
            bounds: bounds.map(LayoutFrame.init),
            metrics: Self.metrics,
            readsRightToLeft: CrestPlatformLayout.readsRightToLeft)
    }

    /// Whether a lift can reach what lies at `frame` in the region
    /// `scrollRegionID` names: nothing covers it, or it is in the list that
    /// covers the others.
    private func isReachable(_ frame: CGRect, in scrollRegionID: UUID?) -> Bool {
        guard let cover else { return true }
        return cover.scrollRegionID == scrollRegionID || !cover.frame.intersects(frame)
    }

    /// Every Space's rows, those a list over them covers as out of view, so a
    /// lift takes no part of a tab it cannot see.
    private func reachableRows() -> [CarryRow] {
        let rows = carryRows()
        guard cover != nil else { return rows }
        return rows.map { row in
            var row = row
            row.shown = row.shown && isReachable(row.frame.rect, in: row.scrollRegionID)
            return row
        }
    }

    /// Every Space's rows, one for each item, resolved into global
    /// coordinates: each row a run lays out, in view or not, and the rows
    /// views measured for the rest, those drawn inside another row included.
    /// While a lift holds the scroll origins still, they are worked out again
    /// only once the rows change.
    private func carryRows() -> [CarryRow] {
        let isFrozen = frozenScrollContentOrigins != nil
        if isFrozen, let carriedRows, carriedRows.revision == rowsRevision { return carriedRows.rows }
        var result: [CarryRow] = []
        for space in Set(rows.keys).union(virtualRuns.keys) {
            var laidOut: Set<BrowserSidebarReorderItemID> = []
            for run in (virtualRuns[space] ?? [:]).values where run.rowStride > 0 && !run.frame.isEmpty {
                for index in run.itemIDs.indices where laidOut.insert(run.itemIDs[index]).inserted {
                    let row = resolved(
                        RegisteredRow(
                            owner: run.id, row: run.row(at: index), scrollRegionID: run.scrollRegionID,
                            isContentRelative: true))
                    let isShown = run.visibleIndices.contains(index)
                    result.append(row.row.carryRow(shown: isShown, scrollRegionID: run.scrollRegionID))
                    for tab in run.splitRows(at: index) where laidOut.insert(tab.id).inserted {
                        let tab = resolved(
                            RegisteredRow(
                                owner: run.id, row: tab, scrollRegionID: run.scrollRegionID, isContentRelative: true))
                        result.append(tab.row.carryRow(shown: isShown, scrollRegionID: run.scrollRegionID))
                    }
                }
            }
            for registration in (rows[space] ?? [:]).values where !laidOut.contains(registration.row.id) {
                result.append(
                    resolved(registration).row.carryRow(shown: true, scrollRegionID: registration.scrollRegionID))
            }
        }
        carriedRows = isFrozen ? (rowsRevision, result) : nil
        return result
    }

    /// The Space the core names `spaceID`, as a page or a row registered it.
    func space(_ spaceID: UUID) -> BrowserSpaceRuntimeAssignment? {
        columns.values.first { $0.space.spaceID == spaceID }?.space
            ?? rows.keys.first { $0.spaceID == spaceID }
            ?? virtualRuns.keys.first { $0.spaceID == spaceID }
    }

    /// Where a lift let go at `point` over the zone the core aimed it at as
    /// `surface` lands: the whole zone, such as a Space's segment.
    func frame(of surface: CarryZoneTarget, at point: CGPoint) -> CGRect? {
        resolvedZones.first { $0.zone.target.carry == surface && $0.zone.frame.contains(point) }?.zone.frame
    }

    /// The rows drawn on the surface of the folder `item`, where each stands
    /// on it, which the folder carries along; none for any other item.
    func folderPreviewRows(for item: BrowserSidebarReorderItem) -> [BrowserSidebarReorderRow] {
        guard case .folder = item, let frame = frame(ofRow: item.id, in: item.spaceAssignment) else { return [] }
        return registeredRows(in: item.spaceAssignment)
            .filter { $0.id != item.id && frame.contains($0.frame) && $0.frame.minY > frame.minY }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map { row in
                row.placed(at: row.frame.offsetBy(dx: -frame.minX, dy: -frame.minY))
            }
    }

    /// How far a row in `section` of `space` moves its icon and title in for
    /// the folders around it, as the sidebar lays the row out.
    func contentIndent(
        of section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment
    ) -> CGFloat {
        var depth = 0
        var visited: Set<UUID> = []
        var parent = section.parentFolderID
        while let id = parent, visited.insert(id).inserted {
            depth += 1
            parent = row(.folder(id), in: space)?.row.section.parentFolderID
        }
        return BrowserFolderLayout.rowContentIndent(depth: depth)
    }

    // MARK: - Actions - Columns

    /// Registers where the page `id` lays out `space`'s sidebar, the column
    /// a lift over it is aimed at, inside the viewport `sidebarViewportID`
    /// shows it through.
    func register(
        column frame: CGRect, of space: BrowserSpaceRuntimeAssignment, sidebarViewportID: UUID?, for id: UUID
    ) {
        columns[id] = (space, frame, sidebarViewportID)
    }

    func removeColumn(for id: UUID) { columns[id] = nil }

    /// Where `space`'s column stands, or nil while no page lays it out.
    func column(of space: BrowserSpaceRuntimeAssignment) -> CGRect? {
        columns.values.first { $0.space == space }?.frame
    }

    private func contentOrigin(for scrollRegionID: UUID?, isContentRelative: Bool) -> CGPoint {
        guard isContentRelative, let scrollRegionID else { return .zero }
        if let frozen = frozenScrollContentOrigins?[scrollRegionID] {
            return frozen
        }
        return liveContentOrigin(for: scrollRegionID, isContentRelative: true)
    }

    private func liveContentOrigin(for scrollRegionID: UUID?, isContentRelative: Bool) -> CGPoint {
        guard isContentRelative, let scrollRegionID else { return .zero }
        if let live = scrollContentOriginProviders[scrollRegionID]?() {
            return live
        }
        return scrollContentOrigins[scrollRegionID] ?? .zero
    }

    private func resolved(_ registration: RegisteredRow) -> RegisteredRow {
        let offset = contentOrigin(for: registration.scrollRegionID, isContentRelative: registration.isContentRelative)
        guard offset != .zero else { return registration }
        var resolved = registration
        resolved.row = registration.row.placed(at: registration.row.frame.offsetBy(dx: offset.x, dy: offset.y))
        return resolved
    }

    private func resolved(_ registration: RegisteredZone) -> RegisteredZone {
        let offset = contentOrigin(for: registration.scrollRegionID, isContentRelative: registration.isContentRelative)
        guard offset != .zero else { return registration }
        var resolved = registration
        resolved.zone.frame = registration.zone.frame.offsetBy(dx: offset.x, dy: offset.y)
        return resolved
    }
}

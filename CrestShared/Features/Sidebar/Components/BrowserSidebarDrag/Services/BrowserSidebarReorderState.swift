import CoreGraphics
import Foundation
import Observation

/// Coordinates lift lifecycle, landing, and layout projection for one sidebar
/// surface: a window's sidebar, or the Space manager, which lays out every
/// Space's sidebar page beside the others as a column. A lift aims at the
/// column the pointer is over, so it reorders within its own Space's page and
/// carries across to another's the same way.
@Observable
@MainActor
final class BrowserSidebarReorderState {
    // MARK: - Types

    struct Lift: Equatable, Sendable {
        let item: BrowserSidebarReorderItem
        let section: BrowserSidebarReorderSection
        let rowSize: CGSize
        let grabOffset: CGSize
        var previewRows: [BrowserSidebarReorderRow] = []
        /// What the lift carries and where the core would let it land, asked
        /// once as it began; nil for a lift whose plan is asked at its drop.
        var plan: BrowserSidebarLiftPlan? = nil
        /// The rows the lift carries, worked out once as it began, since
        /// every row asks whether it is one of them each time it renders.
        var rowIDs: Set<BrowserSidebarReorderItemID> = []
    }

    // MARK: - Static Variables

    /// How long a row ignores its own activation after being dropped.
    static let activationSuppression: Duration = .milliseconds(100)

    /// Backstop for a provider query that never starts or completes a native drag.
    static let stagedLiftExpiration = BrowserTabDragState.sessionExpiration

    /// Backstop for a landing whose animation or display callback is lost.
    private static let landingExpiration: Duration = .seconds(1)

    /// Taller blocks use their moving edge when crossing another row.
    static let movingEdgeProbeMinimumHeight = CrestLayout.sidebarRowHeight * 1.5

    /// A small buffer beyond the visible sidebar before a tab offers a split.
    static let sidebarExitBuffer: CGFloat = 24

    /// Per-row gap state for non-virtual containers (folders, splits) so
    /// moving a drag gap between rows invalidates only the 1–2 rows whose
    /// spacing actually changed rather than all 14 folders.
    @Observable
    @MainActor
    final class RowGapSlot {
        fileprivate(set) var topSpace: CGFloat = 0
        fileprivate(set) var bottomSpace: CGFloat = 0
    }

    /// Per-section gap state so dragging inside one section invalidates only
    /// what draws that section's gap instead of every folder in the Space.
    @Observable
    @MainActor
    final class SectionGapSlot {
        fileprivate(set) var gap: BrowserSidebarReorderLayout.Gap?
        fileprivate(set) var gapHeight: CGFloat = 0
    }

    private struct SectionGapKey: Hashable {
        let space: BrowserSpaceRuntimeAssignment
        let section: BrowserSidebarReorderSection
    }

    // MARK: - Variables

    private(set) var lift: Lift?
    /// Updated at 120 Hz during a drag without invalidating SwiftUI views; the
    /// floating preview window and edge autoscroll observe pointer moves
    /// directly via `addPointerObserver`.
    @ObservationIgnored private(set) var pointer: CGPoint = .zero
    @ObservationIgnored private var pointerObservers: [UUID: @MainActor (CGPoint) -> Void] = [:]
    private(set) var resolvedTarget: BrowserSidebarReorderTarget? {
        didSet { syncTargetHighlights() }
    }
    /// Non-nil only while a drag hovers the page area for Split View insertion,
    /// keeping `BrowserRootPageSurface` completely idle during sidebar drags.
    private(set) var splitInsertionTarget: BrowserSidebarReorderTarget?
    /// Folder currently targeted for dropping inside, or nil when reordering
    /// between rows, so folder surfaces stay idle during row reordering.
    private(set) var targetedFolderID: UUID?
    /// Current tab currently targeted for creating a new folder, or nil when
    /// reordering between rows, so tab outlines stay idle during reordering.
    private(set) var createFolderTargetTabID: UUID?
    /// What the person is told of the target the lift is over when the core
    /// refuses it there, whatever the lift carries; releasing there commits
    /// nothing.
    private(set) var constraintMessage: String?
    private(set) var layout = BrowserSidebarReorderLayout() {
        didSet { syncLayoutSlots(to: layout) }
    }
    /// Flips only when a reorder layout starts or ends, letting virtual runs
    /// avoid observing every gap movement across unrelated sections.
    private(set) var isLayoutActive = false
    /// Stable height of the lifted item/batch while a layout is active, so
    /// non-virtual containers never observe `layout` just for lifted height.
    private(set) var activeLiftHeight: CGFloat = 0
    @ObservationIgnored private var sectionGapSlots: [SectionGapKey: SectionGapSlot] = [:]
    @ObservationIgnored private var activeGapKey: SectionGapKey?
    @ObservationIgnored private var rowGapSlots: [BrowserSidebarReorderItemID: RowGapSlot] = [:]
    @ObservationIgnored private var activeRowGapID: BrowserSidebarReorderItemID?
    @ObservationIgnored private var cachedVisibleZones:
        (
            space: BrowserSpaceRuntimeAssignment,
            rowsRevision: Int,
            zonesCount: Int,
            layout: BrowserSidebarReorderLayout,
            zones: [BrowserSidebarReorderZone]
        )?
    /// Current preview shape, updated only when the preview actually morphs
    /// (row <-> pinned tile <-> split card) rather than on every row crossed.
    private(set) var previewShape: BrowserTabDragPreviewShape?
    @ObservationIgnored private var lastPreviewShape: BrowserTabDragPreviewShape?
    private(set) var landingPreview: BrowserSidebarFloatingLift?
    @ObservationIgnored weak var landingPresenter: (any BrowserSidebarLandingPresenter)?
    @ObservationIgnored private var landingExpirationTask: Task<Void, Never>?
    @ObservationIgnored private var landingDestination: BrowserSidebarDropReceipt?
    @ObservationIgnored private var landingRowHeights: [BrowserSidebarReorderItemID: CGFloat] = [:]
    /// The section order a lift's insertion reads, worked out once per target
    /// and row registration rather than by every row as it renders.
    @ObservationIgnored private var insertionOrder: InsertionOrder?
    /// The insertion the open gap was laid out for, where a lift aimed back
    /// into the gap lands, even after it passed over a row beside the gap.
    @ObservationIgnored private var gapTarget: BrowserSidebarReorderTarget?

    func landingRevealID(for item: BrowserSidebarReorderItem) -> UUID? {
        guard let landing = landingPreview?.landing,
            receivesLanding(item)
        else { return nil }
        return landing.id
    }

    func landingHeight(for item: BrowserSidebarReorderItem) -> CGFloat? {
        guard landingPreview != nil, receivesLanding(item) else { return nil }
        return landingRowHeights[item.id]
    }

    func holdsLandingHeight(for folder: BrowserFolderRuntimeAssignment) -> Bool {
        landingPreview != nil && landingDestination?.assignment.spaceID == folder.spaceID
            && landingDestination?.assignment.profileID == folder.profileID
            && landingRowHeights[.folder(folder.folderID)] != nil
    }

    func revealLanding(_ id: UUID) {
        guard landingPreview?.landing?.id == id else { return }
        landingPreview?.landing?.isRevealing = true
    }

    func landingRowIsReady(_ id: UUID) {
        guard landingPreview?.landing?.id == id else { return }
        landingPresenter?.landingRowIsReady(id)
    }

    func hidesSource(_ item: BrowserSidebarReorderItem) -> Bool {
        isLifted(item.id) || (landingPreview?.landing?.isRevealing == false && receivesLanding(item))
    }

    private func receivesLanding(_ item: BrowserSidebarReorderItem) -> Bool {
        landingPreview?.landing?.joinsSurface == false && landingDestination?.assignment == item.spaceAssignment
            && landingDestination?.rows.contains(item.id) == true
    }

    func finishLanding(_ id: UUID) {
        guard landingPreview?.landing?.id == id else { return }
        landingExpirationTask?.cancel()
        landingExpirationTask = nil
        landingPreview = nil
        landingDestination = nil
        landingRowHeights = [:]
        landingPresenter?.removeLanding(id)
    }

    @ObservationIgnored private var verticalDirection: CGFloat = 0
    /// The Space whose column the lift was last aimed at; nil before it left
    /// its own.
    @ObservationIgnored private var aimedSpace: BrowserSpaceRuntimeAssignment?

    /// The Space the lift is aimed at: the one whose column the pointer was
    /// last over, or the lift's own.
    var targetSpace: BrowserSpaceRuntimeAssignment? {
        aimedSpace ?? lift?.item.spaceAssignment
    }

    private let geometry = BrowserSidebarReorderGeometry()

    // Staging holds the pager still before native input confirms a moving lift.
    private var stagedLift:
        (item: BrowserSidebarReorderItem, section: BrowserSidebarReorderSection, plan: BrowserSidebarLiftPlan?)?
    @ObservationIgnored private var stagedLiftExpirationTask: Task<Void, Never>?
    @ObservationIgnored private let stagedLiftExpiration: Duration
    /// The clock the drag's recovery deadlines wait on.
    @ObservationIgnored private let clock: any Clock<Duration>

    init(
        stagedLiftExpiration: Duration = BrowserSidebarReorderState.stagedLiftExpiration,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.stagedLiftExpiration = stagedLiftExpiration
        self.clock = clock
    }
    private(set) var isSuppressingActivation = false
    // Latch the content host for the drag so its WebView does not change parents repeatedly.
    private(set) var hasEnteredSplitContent = false
    var suppressesActivation: Bool {
        isDragging || isSuppressingActivation
    }
    @ObservationIgnored private var activationSuppressionTask: Task<Void, Never>?

    var isDragging: Bool { lift != nil }
    var hasLiftInFlight: Bool { lift != nil || stagedLift != nil }

    @ObservationIgnored private var sessionGeneration: UInt64 = 0

    var sessionToken: BrowserDragSessionToken? {
        hasLiftInFlight ? BrowserDragSessionToken(generation: sessionGeneration) : nil
    }

    @ObservationIgnored private var pointerContinuation:
        (
            session: BrowserDragSessionToken, update: (CGPoint, Bool) -> Void
        )?
    @ObservationIgnored private var lastPointerEvent: (timestamp: TimeInterval, released: Bool)?

    func retainPointerContinuation(
        session: BrowserDragSessionToken, update: @escaping (CGPoint, Bool) -> Void
    ) {
        guard sessionToken == session else { return }
        pointerContinuation = (session, update)
        lastPointerEvent = nil
    }

    func forwardPointerContinuation(at point: CGPoint, released: Bool, eventTimestamp: TimeInterval) {
        guard let continuation = pointerContinuation, continuation.session == sessionToken else { return }
        // Retained Space panes can each observe the same native window event.
        guard lastPointerEvent?.timestamp != eventTimestamp || lastPointerEvent?.released != released else { return }
        lastPointerEvent = (eventTimestamp, released)
        if released { pointerContinuation = nil }
        continuation.update(point, released)
    }

    func addPointerObserver(_ observer: @escaping @MainActor (CGPoint) -> Void) -> UUID {
        let id = UUID()
        pointerObservers[id] = observer
        return id
    }

    func removePointerObserver(_ id: UUID) {
        pointerObservers[id] = nil
    }

    private func notifyPointerObservers() {
        let current = pointer
        for observer in pointerObservers.values {
            observer(current)
        }
    }

    func rowGapSlot(for itemID: BrowserSidebarReorderItemID) -> RowGapSlot {
        if let existing = rowGapSlots[itemID] {
            return existing
        }
        let slot = RowGapSlot()
        if isLayoutActive {
            slot.topSpace = layout.topSpace(for: itemID)
            slot.bottomSpace = layout.bottomSpace(for: itemID)
        }
        rowGapSlots[itemID] = slot
        return slot
    }

    func sectionGapSlot(
        for section: BrowserSidebarReorderSection,
        in space: BrowserSpaceRuntimeAssignment
    ) -> SectionGapSlot {
        let key = SectionGapKey(space: space, section: section)
        if let existing = sectionGapSlots[key] {
            return existing
        }
        let slot = SectionGapSlot()
        if activeGapKey == key {
            slot.gap = layout.gap
            slot.gapHeight = layout.gapHeight
        }
        sectionGapSlots[key] = slot
        return slot
    }

    private func syncTargetHighlights() {
        let nextSplit: BrowserSidebarReorderTarget? =
            resolvedTarget?.kind.splitInsertion != nil ? resolvedTarget : nil
        if splitInsertionTarget != nextSplit {
            splitInsertionTarget = nextSplit
        }
        let nextFolderID = resolvedTarget?.kind.targetedFolderID
        if targetedFolderID != nextFolderID {
            targetedFolderID = nextFolderID
        }
        let nextCreateTabID = resolvedTarget?.kind.createCurrentFolderTabID
        if createFolderTargetTabID != nextCreateTabID {
            createFolderTargetTabID = nextCreateTabID
        }
    }

    private func syncLayoutSlots(to next: BrowserSidebarReorderLayout) {
        if isLayoutActive != next.isActive {
            isLayoutActive = next.isActive
        }
        let nextLiftHeight = next.isActive ? next.height : 0
        if activeLiftHeight != nextLiftHeight {
            activeLiftHeight = nextLiftHeight
        }
        let nextKey: SectionGapKey? =
            next.isActive
            ? next.gap.map { gap in
                let space = resolvedTarget?.kind.insertion?.space ?? lift?.item.spaceAssignment
                return space.map { SectionGapKey(space: $0, section: gap.section) }
            } ?? nil
            : nil
        if let previousKey = activeGapKey, previousKey != nextKey, let previousSlot = sectionGapSlots[previousKey] {
            if previousSlot.gap != nil || previousSlot.gapHeight != 0 {
                previousSlot.gap = nil
                previousSlot.gapHeight = 0
            }
        }
        activeGapKey = nextKey
        if let nextKey, let slot = sectionGapSlots[nextKey] {
            if slot.gap != next.gap { slot.gap = next.gap }
            if slot.gapHeight != next.gapHeight { slot.gapHeight = next.gapHeight }
        }
        if !next.isActive && !sectionGapSlots.isEmpty {
            for slot in sectionGapSlots.values where slot.gap != nil || slot.gapHeight != 0 {
                slot.gap = nil
                slot.gapHeight = 0
            }
        }

        let nextRowGapID: BrowserSidebarReorderItemID? =
            if next.isActive {
                switch next.gap?.anchor {
                case .before(let id)?, .after(let id)?: id
                default: nil
                }
            } else {
                nil
            }
        if let previousID = activeRowGapID, previousID != nextRowGapID, let previousSlot = rowGapSlots[previousID] {
            if previousSlot.topSpace != 0 { previousSlot.topSpace = 0 }
            if previousSlot.bottomSpace != 0 { previousSlot.bottomSpace = 0 }
        }
        activeRowGapID = nextRowGapID
        if let nextRowGapID, let slot = rowGapSlots[nextRowGapID] {
            let nextTop = next.topSpace(for: nextRowGapID)
            let nextBottom = next.bottomSpace(for: nextRowGapID)
            if slot.topSpace != nextTop { slot.topSpace = nextTop }
            if slot.bottomSpace != nextBottom { slot.bottomSpace = nextBottom }
        }
        if !next.isActive && !rowGapSlots.isEmpty {
            for slot in rowGapSlots.values where slot.topSpace != 0 || slot.bottomSpace != 0 {
                slot.topSpace = 0
                slot.bottomSpace = 0
            }
        }
        cachedVisibleZones = nil
    }

    func isLifted(_ id: BrowserSidebarReorderItemID) -> Bool {
        lift?.rowIDs.contains(id) == true
    }

    // MARK: - Geometry registration

    @discardableResult
    func register(
        row: BrowserSidebarReorderRow,
        owner: UUID,
        scrollRegionID: UUID? = nil,
        isContentRelative: Bool = false
    ) -> BrowserSidebarReorderRow {
        let globalRow = geometry.globalRow(
            row, scrollRegionID: scrollRegionID, isContentRelative: isContentRelative)
        // Freeze transformed rows during a lift; accept newly revealed lazy rows.
        // What a frozen row measures is kept for when the lift ends.
        guard !isDragging || geometry.row(row.id, in: row.space) == nil else {
            geometry.hold(
                row: row, owner: owner, scrollRegionID: scrollRegionID,
                isContentRelative: isContentRelative)
            return globalRow
        }
        geometry.register(
            row: row, owner: owner, scrollRegionID: scrollRegionID,
            isContentRelative: isContentRelative)
        return globalRow
    }

    func removeRow(_ id: BrowserSidebarReorderItemID, owner: UUID) {
        geometry.removeRow(id, owner: owner)
    }

    func register(virtualRun run: BrowserSidebarReorderGeometry.VirtualRowRun) {
        guard !isDragging || !geometry.hasVirtualRun(for: run.id, in: run.space) else {
            geometry.hold(virtualRun: run)
            return
        }
        geometry.register(virtualRun: run)

    }

    func removeVirtualRun(for id: UUID, in space: BrowserSpaceRuntimeAssignment) {
        geometry.removeVirtualRun(for: id, in: space)
    }

    private func registeredRows(in space: BrowserSpaceRuntimeAssignment) -> [BrowserSidebarReorderRow] {
        geometry.registeredRows(in: space)
    }

    func selectionRows(in space: BrowserSpaceRuntimeAssignment) -> [BrowserSidebarReorderRow] {
        geometry.selectionRows(in: space)
    }

    func register(
        zone: BrowserSidebarReorderZone,
        for id: UUID,
        sidebarViewportID: UUID? = nil,
        scrollRegionID: UUID? = nil,
        isContentRelative: Bool = false
    ) {
        guard !isDragging || geometry.zones[id] == nil else {
            geometry.hold(
                zone: zone, for: id, sidebarViewportID: sidebarViewportID, scrollRegionID: scrollRegionID,
                isContentRelative: isContentRelative)
            return
        }
        geometry.register(
            zone: zone, for: id, sidebarViewportID: sidebarViewportID, scrollRegionID: scrollRegionID,
            isContentRelative: isContentRelative)
    }

    func register(scrollContentOrigin origin: CGPoint, for id: UUID) {
        geometry.register(scrollContentOrigin: origin, for: id)
    }

    func register(scrollContentOriginProvider provider: (@MainActor () -> CGPoint?)?, for id: UUID) {
        geometry.register(scrollContentOriginProvider: provider, for: id)
    }

    /// Where the scroll viewport `id` names shows its rows, the part of them
    /// a click can reach.
    func scrollRegionFrame(for id: UUID) -> CGRect? { geometry.scrollRegions[id] }

    /// Where the row of `item` in `space` is now, in the sidebar's global
    /// space, while it scrolls in the region `scrollRegionID` names, or stands
    /// above the list as a pinned tile for nil; nil while no row of it is laid
    /// out there.
    func registeredFrame(
        of item: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment, scrollRegionID: UUID?
    ) -> CGRect? {
        guard let registered = geometry.row(item, in: space), registered.scrollRegionID == scrollRegionID else {
            return nil
        }
        return registered.row.frame
    }

    func register(
        selectionTarget itemID: BrowserSelectionItemID,
        in space: BrowserSpaceRuntimeAssignment,
        frame: CGRect,
        for id: UUID,
        sidebarViewportID: UUID? = nil,
        scrollRegionID: UUID? = nil,
        isContentRelative: Bool = false
    ) {
        geometry.register(
            selectionTarget: itemID,
            in: space,
            frame: frame,
            for: id,
            sidebarViewportID: sidebarViewportID,
            scrollRegionID: scrollRegionID,
            isContentRelative: isContentRelative
        )
    }

    func removeSelectionTarget(for id: UUID) {
        geometry.removeSelectionTarget(for: id)
    }

    func updateSelectionControl(_ control: BrowserSidebarReorderGeometry.SelectionControl?, for owner: UUID) {
        geometry.updateSelectionControl(control, for: owner)
    }

    func containsSelectionControl(at point: CGPoint, in space: BrowserSpaceRuntimeAssignment) -> Bool {
        geometry.containsSelectionControl(at: point, in: space)
    }

    func selectionItem(
        at globalPoint: CGPoint,
        in space: BrowserSpaceRuntimeAssignment
    ) -> BrowserSelectionItemID? {
        geometry.selectionItem(at: globalPoint, in: space)
    }

    func setRowSelectionDisabled(
        _ disabled: Bool,
        for itemID: BrowserSidebarReorderItemID,
        in space: BrowserSpaceRuntimeAssignment,
        owner: UUID
    ) {
        geometry.setRowSelectionDisabled(disabled, for: itemID, in: space, owner: owner)
    }

    func auxiliaryClickTabID(
        at globalPoint: CGPoint,
        in space: BrowserSpaceRuntimeAssignment
    ) -> UUID? {
        geometry.auxiliaryClickTabID(at: globalPoint, in: space)
    }

    func register(sidebarViewport frame: CGRect, for id: UUID) {
        geometry.register(sidebarViewport: frame, for: id)
    }

    func removeSidebarViewport(for id: UUID) { geometry.removeSidebarViewport(for: id) }

    /// Registers where the page `id` lays out `space`'s sidebar, the column
    /// a lift over it is aimed at, inside the viewport `sidebarViewportID`
    /// shows it through.
    func register(
        column frame: CGRect, of space: BrowserSpaceRuntimeAssignment, sidebarViewportID: UUID?, for id: UUID
    ) {
        geometry.register(column: frame, of: space, sidebarViewportID: sidebarViewportID, for: id)
    }

    func removeColumn(for id: UUID) { geometry.removeColumn(for: id) }

    func removeZone(for id: UUID) { geometry.removeZone(for: id) }
    func register(scrollRegionFrame frame: CGRect, for id: UUID) {
        geometry.register(scrollRegionFrame: frame, for: id)
        if isDragging { resolveTarget() }
    }

    func removeScrollRegion(for id: UUID) {
        geometry.removeScrollRegion(for: id)
        if isDragging { resolveTarget() }
    }

    func scrollableContentDidMove(in id: UUID, by offsetY: CGFloat) {
        guard isDragging, offsetY != 0 else { return }
        geometry.scrollableContentDidMove(in: id, by: offsetY)
        refreshLayout()
        resolveTarget()
    }

    /// The zones a lift aimed at `space` reaches, as the lift lays them out:
    /// that Space's, and those drawn outside every Space's page.
    private func visibleZones(
        in space: BrowserSpaceRuntimeAssignment?,
        pinned precomputedPinned: (layout: BrowserPinnedTabReorderLayout, frame: CGRect, emptyHeight: CGFloat)? = nil
    ) -> [BrowserSidebarReorderZone] {
        let pinned = precomputedPinned ?? space.flatMap(pinnedGeometry(in:))
        var result = geometry.resolvedZones.compactMap { registration -> BrowserSidebarReorderZone? in
            if let zoneSpace = registration.zone.space, zoneSpace != space { return nil }
            let projected: CGRect?
            if let section = registration.zone.target.section, section.usesGridOrdering,
                let pinned, registration.zone.frame.intersects(pinned.frame)
            {
                projected = CGRect(
                    origin: pinned.frame.origin,
                    size: CGSize(
                        width: pinned.frame.width, height: max(pinned.layout.height, pinned.emptyHeight)))
            } else {
                projected = layout.frame(for: registration.zone)
            }
            guard var frame = projected else { return nil }
            if let regionID = registration.scrollRegionID {
                guard let viewport = geometry.scrollRegions[regionID] else { return nil }
                frame = frame.intersection(viewport)
            }
            if let viewportID = registration.sidebarViewportID {
                guard let viewport = geometry.sidebarViewports[viewportID] else { return nil }
                frame = frame.intersection(viewport)
                guard !frame.isNull, !frame.isEmpty else { return nil }
                if registration.zone.target.section != nil {
                    frame.size.width =
                        viewport.maxX + Self.sidebarExitBuffer - frame.minX
                }
            }
            guard !frame.isNull, !frame.isEmpty else { return nil }
            var zone = registration.zone
            zone.frame = frame
            return zone
        }
        // Synthesize current-tab nesting zones directly from already-measured
        // current tab rows so rows do not need a second geometry observer.
        if let space {
            for registration in geometry.rows(in: space).values {
                let row = registration.row
                guard row.parentItemID == nil,
                    case .tab(let tabID) = row.id,
                    row.section == .tabs(placement: .current, folderID: nil),
                    let projected = layout.frame(for: row)
                else { continue }
                var frame = BrowserSidebarReorderZone.nestingFrame(for: projected)
                if let regionID = registration.scrollRegionID {
                    guard let viewport = geometry.scrollRegions[regionID] else { continue }
                    frame = frame.intersection(viewport)
                }
                guard !frame.isNull, !frame.isEmpty else { continue }
                result.append(
                    BrowserSidebarReorderZone(
                        target: .currentTab(tabID),
                        frame: frame,
                        minimumHeight: 0,
                        supportsTouch: false,
                        space: space
                    )
                )
            }
        }
        return result
    }

    /// How `space`'s pinned grid lays out the tiles `ids` while a lift is in
    /// flight: without the lifted tiles in the Space they leave, and with a
    /// slot open where a tile is aimed into it.
    func pinnedLayout(ids: [BrowserSidebarReorderItemID], in space: BrowserSpaceRuntimeAssignment)
        -> BrowserPinnedTabReorderLayout
    {
        guard let lift, case .tab = lift.item else { return BrowserPinnedTabReorderLayout(ids: ids) }
        let leaves = lift.item.spaceAssignment == space
        var insertionIndex: Int?
        if let insertion = resolvedTarget?.kind.insertion, insertion.space == space,
            insertion.section.usesGridOrdering, constraintMessage == nil
        {
            insertionIndex = insertion.index
        }
        guard leaves || insertionIndex != nil else { return BrowserPinnedTabReorderLayout(ids: ids) }
        var result =
            leaves
            ? BrowserPinnedTabReorderLayout(ids: ids, liftedID: lift.item.id) : BrowserPinnedTabReorderLayout(ids: ids)
        if leaves { result.liftedIDs = lift.rowIDs }
        result.insertionIndex = insertionIndex
        return result
    }

    /// `space`'s pinned grid as the lift lays it out, where it stands, and
    /// how tall it stays while empty.
    private func pinnedGeometry(in space: BrowserSpaceRuntimeAssignment)
        -> (layout: BrowserPinnedTabReorderLayout, frame: CGRect, emptyHeight: CGFloat)?
    {
        guard let lift else { return nil }
        // The dragged row can leave its list's run of rows before the grid
        // takes it.
        let column =
            space == lift.item.spaceAssignment
            ? frame(ofRow: lift.item.id, in: space) ?? layout.sourceFrame : columnFrame(of: space)
        guard !column.isEmpty else { return nil }
        let section = BrowserSidebarReorderSection.tabs(placement: .pinned, folderID: nil)
        guard let zone = restingZone(for: section, in: space, inColumn: column) else { return nil }
        let ordered = section.rows(from: registeredRows(in: space))
        let emptyHeight = max(zone.minimumHeight, ordered.isEmpty ? zone.frame.height : 0)
        return (
            pinnedLayout(ids: ordered.map(\.id), in: space).applyingPreferences(
                width: zone.frame.width, touch: zone.supportsTouch), zone.frame, emptyHeight
        )
    }

    /// Where `space`'s column stands: the page laying out its sidebar, or the
    /// lift's source while no page registered one.
    private func columnFrame(of space: BrowserSpaceRuntimeAssignment) -> CGRect {
        geometry.column(of: space) ?? layout.sourceFrame
    }

    func register(
        splitCardFrame frame: CGRect,
        for tabID: UUID,
        in space: BrowserSpaceRuntimeAssignment,
        owner: UUID
    ) {
        geometry.register(splitCardFrame: frame, for: tabID, in: space, owner: owner)
    }

    func removeSplitCardFrame(for tabID: UUID, owner: UUID) {
        geometry.removeSplitCardFrame(for: tabID, owner: owner)
    }

    func frame(ofRow id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> CGRect? {
        geometry.row(id, in: space)?.row.frame
    }

    /// Every row `space`'s page lays out, nested ones too, where it rests.
    func restingRows(in space: BrowserSpaceRuntimeAssignment) -> [BrowserSidebarReorderRow] {
        geometry.rows(in: space).values.map(\.row)
    }

    // MARK: - Drag lifecycle
    func stage(
        item: BrowserSidebarReorderItem,
        section: BrowserSidebarReorderSection,
        plan: BrowserSidebarLiftPlan? = nil
    ) {
        cancel()
        sessionGeneration &+= 1
        stagedLift = (item, section, plan)
        armStagedLiftExpiration()
    }

    private func armStagedLiftExpiration() {
        stagedLiftExpirationTask?.cancel()
        let delay = stagedLiftExpiration
        let clock = clock
        stagedLiftExpirationTask = Task { @MainActor [weak self] in
            try? await clock.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            stagedLiftExpirationTask = nil
            guard lift == nil else { return }
            stagedLift = nil
        }
    }

    private func cancelStagedLiftExpiration() {
        stagedLiftExpirationTask?.cancel()
        stagedLiftExpirationTask = nil
    }

    func begin(
        item: BrowserSidebarReorderItem,
        section: BrowserSidebarReorderSection,
        at pointer: CGPoint,
        plan: BrowserSidebarLiftPlan? = nil
    ) {
        pointerContinuation = nil
        lastPointerEvent = nil
        if stagedLift?.item.id != item.id || stagedLift?.section != section {
            sessionGeneration &+= 1
        }
        if let id = landingPreview?.landing?.id { finishLanding(id) }
        geometry.freezeScrollOrigins()
        let frame = frame(ofRow: item.id, in: item.spaceAssignment)
        let rowIDs = item.selectionRowIDs
        lift = Lift(
            item: item,
            section: section,
            rowSize: frame?.size ?? .zero,
            grabOffset: CGSize(
                width: pointer.x - (frame?.minX ?? pointer.x),
                height: pointer.y - (frame?.minY ?? pointer.y)
            ),
            previewRows: item.selection == nil
                ? folderPreviewRows(for: item)
                : selectionRows(in: item.spaceAssignment).filter { rowIDs.contains($0.id) },
            plan: plan,
            rowIDs: rowIDs
        )
        stagedLift = nil
        cancelStagedLiftExpiration()
        hasEnteredSplitContent = false
        verticalDirection = 0
        aimedSpace = nil
        lastPreviewShape = nil
        previewShape = nil
        self.pointer = pointer
        if let frame {
            layout = BrowserSidebarReorderLayout(
                sourceID: item.id, sourceFrame: frame,
                hiddenIDs: Set(lift?.previewRows.map(\.id) ?? []).union(item.selectionHiddenRowIDs),
                sourceIsGrid: section.usesGridOrdering)
            if item.selection != nil {
                let selectedRows = lift?.previewRows ?? []
                layout.removedFrames = selectedRows.filter { !$0.usesGridOrdering }.map(\.frame)
                layout.batchHeight = selectedRows.reduce(CGFloat.zero) {
                    $0 + ($1.usesGridOrdering ? BrowserTabDragPreviewLayout.rowSize.height : $1.frame.height)
                }
            }
            let ordered = section.rows(from: registeredRows(in: item.spaceAssignment))
            let candidates = ordered.filter { !layout.hiddenIDs.contains($0.id) }
            let index = ordered.prefix { $0.id != item.id }.filter { !layout.hiddenIDs.contains($0.id) }
                .count
            resolvedTarget = BrowserSidebarReorderTarget(
                kind: .insert(
                    section: section, beforeID: candidates.dropFirst(index).first?.id, index: index,
                    space: item.spaceAssignment))
            refreshLayout()
            let shape = liftTargetShape
            lastPreviewShape = shape
            previewShape = shape
        } else {
            resolveTarget()
        }
        validateTarget()
        let finalShape = liftTargetShape
        if previewShape != finalShape { previewShape = finalShape }
        notifyPointerObservers()
    }

    func folderPreviewRows(for item: BrowserSidebarReorderItem) -> [BrowserSidebarReorderRow] {
        guard case .folder = item, let frame = frame(ofRow: item.id, in: item.spaceAssignment) else { return [] }
        return registeredRows(in: item.spaceAssignment)
            .filter { $0.id != item.id && frame.contains($0.frame) && $0.frame.minY > frame.minY }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map { row in
                BrowserSidebarReorderRow(
                    id: row.id, space: row.space, section: row.section,
                    frame: row.frame.offsetBy(dx: -frame.minX, dy: -frame.minY))
            }
    }

    func update(pointer: CGPoint) {
        if lift == nil, let staged = stagedLift {
            begin(item: staged.item, section: staged.section, at: pointer, plan: staged.plan)
        }
        guard lift != nil else { return }
        let delta = pointer.y - self.pointer.y
        if abs(delta) > 0.5 { verticalDirection = delta > 0 ? 1 : -1 }
        self.pointer = pointer
        resolveTarget()
        notifyPointerObservers()
    }

    /// Captures the projected slot and keeps the art while the core places the lift.
    func prepareLanding() -> BrowserSidebarFloatingLift? {
        guard constraintMessage == nil, var preview = liftPreview else { return nil }
        let zone = resolvedTarget?.kind.landingZone
        let frame =
            landingFrame
            ?? zone.flatMap { target in
                visibleZones(in: targetSpace).first { $0.target == target && $0.frame.contains(pointer) }?.frame
            }
        guard let frame, !frame.isEmpty else { return nil }
        let landing = BrowserSidebarReorderLanding(frame: frame, joinsSurface: zone != nil)
        guard landingPresenter?.retainPreview(for: landing, of: preview.item, from: self) == true else { return nil }
        preview.landing = landing
        return preview
    }

    /// The row stays hidden during the flight, in the Space where the core
    /// placed it. A folder or Space button has its own visible surface.
    func land(_ preview: BrowserSidebarFloatingLift, receipt: BrowserSidebarDropReceipt?) {
        guard let landing = preview.landing else { return }
        guard let receipt, landingPresenter?.animateLanding(landing) == true else {
            landingPresenter?.removeLanding(landing.id)
            return
        }
        landingDestination = receipt
        if !landing.joinsSurface {
            for row in preview.previewRows where row.id.folderID != nil && receipt.rows.contains(row.id) {
                landingRowHeights[row.id] = row.frame.height
            }
            if preview.item.id.folderID != nil, receipt.rows.contains(preview.item.id) {
                landingRowHeights[preview.item.id] = preview.sourceSize.height
            }
        }
        landingPreview = preview
        let clock = clock
        let id = landing.id
        landingExpirationTask = Task { [weak self] in
            try? await clock.sleep(for: Self.landingExpiration)
            guard !Task.isCancelled else { return }
            self?.finishLanding(id)
        }
    }

    func end(suppressReleaseActivation: Bool = true) -> BrowserSidebarReorderDrop? {
        defer {
            pointerContinuation = nil
            lastPointerEvent = nil
            if lift != nil, suppressReleaseActivation { suppressActivation() }
            lift = nil
            geometry.unfreezeScrollOrigins()
            geometry.registerHeld()
            stagedLift = nil
            cancelStagedLiftExpiration()
            resolvedTarget = nil
            layout = BrowserSidebarReorderLayout()
            lastPreviewShape = nil
            previewShape = nil
            hasEnteredSplitContent = false
            constraintMessage = nil
            aimedSpace = nil
        }
        guard constraintMessage == nil, let lift, let target = resolvedTarget else { return nil }
        return BrowserSidebarReorderDrop(item: lift.item, target: target, plan: lift.plan)
    }

    func cancel(session: BrowserDragSessionToken) {
        guard sessionToken == session else { return }
        cancel()
    }

    func cancel() {
        pointerContinuation = nil
        lastPointerEvent = nil
        if let id = landingPreview?.landing?.id { finishLanding(id) }
        if lift != nil { suppressActivation() }
        lift = nil
        geometry.unfreezeScrollOrigins()
        geometry.registerHeld()
        stagedLift = nil
        cancelStagedLiftExpiration()
        resolvedTarget = nil
        layout = BrowserSidebarReorderLayout()
        lastPreviewShape = nil
        previewShape = nil
        hasEnteredSplitContent = false
        constraintMessage = nil
        aimedSpace = nil
    }

    func yieldToCompetingInteraction() {
        cancel()
    }

    func suppressActivation() {
        isSuppressingActivation = true
        activationSuppressionTask?.cancel()
        activationSuppressionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(
                for: Self.activationSuppression
            )
            guard !Task.isCancelled else { return }
            self?.isSuppressingActivation = false
        }
    }

    // MARK: - Displacement
    func displacement(for id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> CGSize {
        let row = lift.flatMap { _ in geometry.row(id, in: space)?.row }
        if let row, row.usesGridOrdering,
            let pinned = pinnedGeometry(in: space), let frame = pinned.layout.frame(for: .tab(id), in: pinned.frame)
        {
            return CGSize(width: frame.minX - row.frame.minX, height: frame.minY - row.frame.minY)
        }
        if layout.isActive, let row, !row.usesGridOrdering, let frame = layout.frame(for: row) {
            return CGSize(width: frame.minX - row.frame.minX, height: frame.minY - row.frame.minY)
        }
        guard let context = insertionContext(for: id, in: space) else { return .zero }
        return context.order.slotLayout.displacement(
            candidateIndex: context.candidateIndex,
            draggedSlot: context.order.draggedSlot,
            insertionIndex: context.order.index
        )
    }

    func incomingLiftReservationHeight(
        for section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment
    ) -> CGFloat {
        guard !isLayoutActive, let lift,
            lift.section != section || lift.item.spaceAssignment != space,
            let insertion = resolvedTarget?.kind.insertion, insertion.section == section, insertion.space == space,
            !section.flowsHorizontally
        else { return 0 }
        return max(0, lift.rowSize.height)
    }

    // MARK: - Drop indicator
    func indicator(
        for id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment
    ) -> BrowserSidebarReorderIndicator? {
        guard let context = insertionContext(for: id, in: space) else { return nil }
        let flowsHorizontally = context.order.section.flowsHorizontally

        if context.candidateIndex == context.order.index {
            return BrowserSidebarReorderIndicator(
                side: .before,
                flowsHorizontally: flowsHorizontally
            )
        }
        if context.order.index >= context.order.candidateCount,
            context.candidateIndex == context.order.candidateCount - 1
        {
            return BrowserSidebarReorderIndicator(
                side: .after,
                flowsHorizontally: flowsHorizontally
            )
        }
        return nil
    }

    func emptySectionIndicator(
        for section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment
    ) -> BrowserSidebarReorderIndicator? {
        guard let lift,
            let insertion = resolvedTarget?.kind.insertion, insertion.section == section, insertion.space == space,
            section.rows(from: registeredRows(in: space)).allSatisfy({ $0.id == lift.item.id })
        else { return nil }
        return BrowserSidebarReorderIndicator(
            side: .before,
            flowsHorizontally: section.flowsHorizontally
        )
    }

    func isTargetedFolder(_ folderID: UUID) -> Bool {
        targetedFolderID == folderID
    }

    // MARK: - Morphing
    var liftTargetShape: BrowserTabDragPreviewShape? {
        guard let lift else { return nil }
        if constraintMessage != nil {
            return lift.section.usesGridOrdering ? .pinnedTile : .row
        }
        guard lift.item.morphsIntoTarget else { return nil }
        // Over no target of its own, a tile stays a tile, and anything else
        // takes the shape it rests in.
        let resting: BrowserTabDragPreviewShape? =
            lastPreviewShape == .pinnedTile ? .pinnedTile : lift.section.restingPreviewShape
        guard let kind = resolvedTarget?.kind else { return resting }
        return kind.previewShape(resting: resting)
    }

    var liftPreview: BrowserSidebarFloatingLift? {
        if let landingPreview { return landingPreview }
        guard let lift else { return nil }
        let shape = previewShape ?? .row
        let pinned =
            shape == .pinnedTile || lift.section.usesGridOrdering
            ? targetSpace.flatMap(pinnedGeometry(in:)) : nil
        var previewGrid = pinned?.layout
        if shape == .pinnedTile, previewGrid?.insertionIndex == nil { previewGrid?.insertionIndex = 0 }
        let pinnedSize =
            pinned.flatMap { previewGrid?.frame(for: .gap, in: $0.frame)?.size }
            ?? BrowserTabDragPreviewLayout.pinnedSize
        return BrowserSidebarFloatingLift(
            item: lift.item,
            shape: shape,
            progress: shape == .row ? 0 : 1,
            pointer: pointer,
            grabOffset: lift.grabOffset,
            rowWidth: lift.section.usesGridOrdering
                ? pinned?.frame.width ?? BrowserTabDragPreviewLayout.defaultRowWidth
                : max(lift.rowSize.width, 1),
            sourceSize: lift.rowSize,
            previewRows: lift.previewRows,
            pinnedTileSize: pinnedSize,
            sidebarBounds: pinned?.frame,
            contentIndent: contentIndent(of: lift.section, in: lift.item.spaceAssignment),
            constraintMessage: constraintMessage
        )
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
            parent = geometry.row(.folder(id), in: space)?.row.section.parentFolderID
        }
        return BrowserFolderLayout.rowContentIndent(depth: depth)
    }

    private var landingFrame: CGRect? {
        guard let lift else { return nil }
        guard let kind = resolvedTarget?.kind else { return frame(ofRow: lift.item.id, in: lift.item.spaceAssignment) }
        let space = targetSpace ?? lift.item.spaceAssignment
        return kind.landingFrame(layout: layout, pinned: pinnedGeometry(in: space), rows: geometry.rows(in: space))
    }

    // MARK: - Resolution

    /// The order of the section a lift would be inserted into, which every
    /// row of it reads to find its own slot.
    private struct InsertionOrder {
        /// The lift, target and row registrations it was worked out for.
        let item: BrowserSidebarReorderItemID
        let target: BrowserSidebarReorderTarget
        let rowSize: CGSize
        let rowsRevision: Int

        let section: BrowserSidebarReorderSection
        /// Each row's place among the section's rows other than the lifted one.
        let candidateIndexes: [BrowserSidebarReorderItemID: Int]
        let candidateCount: Int
        let draggedSlot: Int
        let index: Int
        let slotLayout: BrowserSidebarReorderSlotLayout
    }

    private struct InsertionContext {
        let order: InsertionOrder
        let candidateIndex: Int
    }

    private func insertionContext(
        for id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment
    ) -> InsertionContext? {
        guard let lift,
            lift.item.id != id,
            let target = resolvedTarget,
            target.kind.insertion?.space == space,
            let order = insertionOrder(for: lift, target: target),
            let candidateIndex = order.candidateIndexes[id]
        else { return nil }
        return InsertionContext(order: order, candidateIndex: candidateIndex)
    }

    /// The insertion order for `lift` at `target`, kept until the lift, the
    /// target or the registered rows change.
    private func insertionOrder(for lift: Lift, target: BrowserSidebarReorderTarget) -> InsertionOrder? {
        if let order = insertionOrder, order.item == lift.item.id, order.target == target,
            order.rowSize == lift.rowSize,
            order.rowsRevision == geometry.rowsRevision
        {
            return order
        }
        guard let insertion = target.kind.insertion else { return nil }
        let (section, index) = (insertion.section, insertion.index)
        let ordered = section.rows(from: registeredRows(in: insertion.space))
        let candidates = ordered.filter { $0.id != lift.item.id }
        let order = InsertionOrder(
            item: lift.item.id, target: target, rowSize: lift.rowSize, rowsRevision: geometry.rowsRevision,
            section: section,
            candidateIndexes: Dictionary(
                candidates.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first }),
            candidateCount: candidates.count,
            draggedSlot: ordered.firstIndex { $0.id == lift.item.id } ?? candidates.count,
            index: index,
            slotLayout: BrowserSidebarReorderSlotLayout(
                rows: ordered,
                fallbackStride: section.usesGridOrdering ? lift.rowSize.width : lift.rowSize.height))
        insertionOrder = order
        return order
    }

    private func resolveTarget() {
        let previousTarget = resolvedTarget
        defer {
            validateTarget()
            if resolvedTarget != previousTarget { refreshLayout() }
            if resolvedTarget != nil { lastPreviewShape = liftTargetShape }
            let nextShape = liftTargetShape
            if previewShape != nextShape { previewShape = nextShape }
        }
        guard let lift else {
            resolvedTarget = nil
            return
        }
        if let column = geometry.column(at: pointer), column != aimedSpace ?? lift.item.spaceAssignment {
            aimedSpace = column
        }
        let space = aimedSpace ?? lift.item.spaceAssignment
        let pinned = pinnedGeometry(in: space)
        let zones = cachedOrVisibleZones(in: space, pinned: pinned)
        if zones.isEmpty, let previousTarget {
            resolvedTarget = previousTarget
            return
        }
        resolvedTarget = BrowserSidebarReorderAim(
            lift: lift, space: space, pointer: pointer, insertionPoint: insertionProbe(for: lift), layout: layout,
            pinned: pinned, zones: zones, rows: geometry.rows(in: space),
            splitCards: Array(geometry.splitCards.values)
        ).target(previousTarget: previousTarget, gapTarget: gapTarget)
        if resolvedTarget?.kind.splitInsertion != nil { hasEnteredSplitContent = true }
    }

    private func cachedOrVisibleZones(
        in space: BrowserSpaceRuntimeAssignment,
        pinned: (layout: BrowserPinnedTabReorderLayout, frame: CGRect, emptyHeight: CGFloat)?
    ) -> [BrowserSidebarReorderZone] {
        let zonesCount = geometry.zones.count
        if let cached = cachedVisibleZones,
            cached.space == space,
            cached.rowsRevision == geometry.rowsRevision,
            cached.zonesCount == zonesCount,
            cached.layout == layout
        {
            return cached.zones
        }
        let zones = visibleZones(in: space, pinned: pinned)
        cachedVisibleZones = (space, geometry.rowsRevision, zonesCount, layout, zones)
        return zones
    }

    /// Asks the lift's plan about the target it is over: a target the core
    /// offers no such drop for resolves to nothing, and one it refuses keeps
    /// its place with the refusal's own words.
    private func validateTarget() {
        guard let plan = lift?.plan, let target = resolvedTarget else {
            constraintMessage = nil
            return
        }
        let verdict = plan.verdict(on: target)
        if !verdict.isOffered { resolvedTarget = nil }
        constraintMessage = verdict.constraintMessage
    }

    // Tall blocks cross neighbours with their moving edge rather than the grabbed header.
    // Over another Space's column the block leaves no hole there to cross, so
    // it lands where the pointer holds it.
    private func insertionProbe(for lift: Lift) -> CGPoint {
        guard layout.isActive,
            lift.rowSize.height > Self.movingEdgeProbeMinimumHeight,
            verticalDirection != 0,
            aimedSpace == nil || aimedSpace == lift.item.spaceAssignment
        else { return pointer }
        let top = pointer.y - lift.grabOffset.height
        return CGPoint(x: pointer.x, y: verticalDirection > 0 ? top + lift.rowSize.height : top)
    }

    private func refreshLayout() {
        guard let lift, layout.isActive else { return }
        var next = layout
        next.sourceFrame = frame(ofRow: lift.item.id, in: lift.item.spaceAssignment) ?? layout.sourceFrame
        let insertion = constraintMessage == nil ? resolvedTarget?.kind.insertion : nil
        // The grid a pin leaves, and the one a pin is aimed into, take their
        // new heights; any other grid keeps its own.
        let source = lift.item.spaceAssignment
        let gridSpaces = [source] + (insertion.map { $0.space == source ? [] : [$0.space] } ?? [])
        next.grids = gridSpaces.compactMap { space in
            guard let pinned = pinnedGeometry(in: space) else { return nil }
            let resizes =
                (space == source && lift.section.usesGridOrdering)
                || (insertion?.space == space && insertion?.section.usesGridOrdering == true)
            return BrowserSidebarReorderLayout.Grid(
                frame: pinned.frame,
                heightDelta: resizes ? max(pinned.emptyHeight, pinned.layout.height) - pinned.frame.height : 0)
        }
        next.gap = nil
        let heldGapTarget = gapTarget
        gapTarget = nil
        if constraintMessage != nil {
            if next != layout { layout = next }
            return
        }
        // The rows hold still as the pointer passes over one it may land on
        // beside the open gap.
        if let rowID = resolvedTarget?.kind.landingRowID, let gap = layout.gapFrame,
            let row = geometry.row(rowID, in: aimedSpace ?? lift.item.spaceAssignment)?.row,
            let frame = layout.frame(for: row),
            min(abs(frame.maxY - gap.minY), abs(gap.maxY - frame.minY)) < gap.height / 2
        {
            next.gap = layout.gap
            gapTarget = heldGapTarget
        }
        if let insertion, !insertion.section.usesGridOrdering {
            let (section, beforeID, space) = (insertion.section, insertion.beforeID, insertion.space)
            let candidates = section.rows(from: registeredRows(in: space))
                .filter { !next.hiddenIDs.contains($0.id) }
            let anchor: BrowserSidebarReorderLayout.Gap.Anchor
            let frame: CGRect
            if let beforeID, let row = candidates.first(where: { $0.id == beforeID }) {
                anchor = .before(beforeID)
                frame = row.frame
            } else if let row = candidates.last {
                anchor = .after(row.id)
                frame = CGRect(x: row.frame.minX, y: row.frame.maxY, width: row.frame.width, height: 0)
            } else if let zone = restingZone(
                for: section, in: space,
                inColumn: space == lift.item.spaceAssignment ? next.sourceFrame : columnFrame(of: space))
            {
                anchor = .emptySection(section, space)
                frame = CGRect(x: zone.frame.minX, y: zone.frame.maxY, width: zone.frame.width, height: 0)
            } else {
                if next != layout { layout = next }
                return
            }
            var parents: Set<UUID> = []
            var parent = section.parentFolderID
            while let id = parent, parents.insert(id).inserted {
                parent = geometry.row(.folder(id), in: space)?.row.section.parentFolderID
            }
            next.gap = BrowserSidebarReorderLayout.Gap(
                section: section, anchor: anchor, frame: frame, containingFolders: parents)
            gapTarget = resolvedTarget
        }
        if next != layout { layout = next }
    }

    private func restingZone(
        for section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment, inColumn frame: CGRect
    ) -> BrowserSidebarReorderZone? {
        geometry.restingZone(for: section, in: space, inColumn: frame)
    }

}

/// A lift released where the core may take it: what was lifted, where it
/// landed, and the plan it carried.
struct BrowserSidebarReorderDrop: Equatable, Sendable {
    let item: BrowserSidebarReorderItem
    let target: BrowserSidebarReorderTarget
    let plan: BrowserSidebarLiftPlan?
}

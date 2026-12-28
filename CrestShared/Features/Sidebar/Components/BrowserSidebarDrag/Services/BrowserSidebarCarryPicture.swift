import CoreGraphics
import Foundation
import Observation

/// What the core last answered for a lift, as the views around it draw it:
/// where it would land, what lights up there, and how the rows make room.
/// Each part is observed on its own and set only where it changed, so a view
/// redraws only for what it reads moving. The last answer of a lift is one
/// nothing redraws after, so each is stored before it is announced; see
/// `BrowserStoreFirstObservable`.
@Observable
@MainActor
final class BrowserSidebarCarryPicture {
    // MARK: - Types

    /// The room beside one row, so moving it from row to row redraws only the
    /// one or two whose spacing changed.
    @Observable
    @MainActor
    final class RowGapSlot: BrowserStoreFirstObservable {
        fileprivate(set) var topSpace: CGFloat {
            get { observed(\.topSpaceStorage, as: \.topSpace) }
            set { publish(newValue, into: \.topSpaceStorage, as: \.topSpace) }
        }
        @ObservationIgnored private var topSpaceStorage: CGFloat = 0
        fileprivate(set) var bottomSpace: CGFloat {
            get { observed(\.bottomSpaceStorage, as: \.bottomSpace) }
            set { publish(newValue, into: \.bottomSpaceStorage, as: \.bottomSpace) }
        }
        @ObservationIgnored private var bottomSpaceStorage: CGFloat = 0

        /// Opens `space` on the side of the row the room stands on.
        fileprivate func show(_ space: (top: CGFloat, bottom: CGFloat)) {
            topSpace = space.top
            bottomSpace = space.bottom
        }
    }

    /// The room in one section, so a lift inside it redraws only what draws
    /// that section's room instead of every folder in the Space.
    @Observable
    @MainActor
    final class SectionGapSlot: BrowserStoreFirstObservable {
        fileprivate(set) var anchor: BrowserSidebarReorderGapAnchor? {
            get { observed(\.anchorStorage, as: \.anchor) }
            set { publish(newValue, into: \.anchorStorage, as: \.anchor) }
        }
        @ObservationIgnored private var anchorStorage: BrowserSidebarReorderGapAnchor?
        fileprivate(set) var gapHeight: CGFloat {
            get { observed(\.gapHeightStorage, as: \.gapHeight) }
            set { publish(newValue, into: \.gapHeightStorage, as: \.gapHeight) }
        }
        @ObservationIgnored private var gapHeightStorage: CGFloat = 0

        /// Opens the room `gapHeight` tall at `anchor`, or closes it for nil.
        fileprivate func show(_ anchor: BrowserSidebarReorderGapAnchor?, gapHeight: CGFloat) {
            self.anchor = anchor
            self.gapHeight = gapHeight
        }
    }

    private struct SectionGapKey: Hashable {
        let spaceID: UUID
        let section: BrowserSidebarReorderSection
    }

    // MARK: - Variables

    /// The carry as the core last aimed it, which goes back with the next
    /// step. Views read the parts of it below.
    @ObservationIgnored private(set) var carry: CarryState?
    /// Where the lift would land if it dropped now.
    private(set) var resolvedTarget: CarryTarget? {
        get { observed(\.resolvedTargetStorage, as: \.resolvedTarget) }
        set { publish(newValue, into: \.resolvedTargetStorage, as: \.resolvedTarget) }
    }
    @ObservationIgnored private var resolvedTargetStorage: CarryTarget?
    /// The place among a list's rows the lift keeps open, which stays while
    /// the lift aims at what one of them makes with it.
    private(set) var openPlace: CarryInsert? {
        get { observed(\.openPlaceStorage, as: \.openPlace) }
        set { publish(newValue, into: \.openPlaceStorage, as: \.openPlace) }
    }
    @ObservationIgnored private var openPlaceStorage: CarryInsert?
    /// Non-nil only while a drag hovers the page area for Split View insertion,
    /// keeping `BrowserRootPageSurface` completely idle during sidebar drags.
    private(set) var splitInsertionTarget: CarryTarget? {
        get { observed(\.splitInsertionTargetStorage, as: \.splitInsertionTarget) }
        set { publish(newValue, into: \.splitInsertionTargetStorage, as: \.splitInsertionTarget) }
    }
    @ObservationIgnored private var splitInsertionTargetStorage: CarryTarget?
    /// Folder currently targeted for dropping inside, or nil when reordering
    /// between rows, so folder surfaces stay idle during row reordering.
    private var targetedFolderID: UUID? {
        get { observed(\.targetedFolderIDStorage, as: \.targetedFolderID) }
        set { publish(newValue, into: \.targetedFolderIDStorage, as: \.targetedFolderID) }
    }
    @ObservationIgnored private var targetedFolderIDStorage: UUID?
    /// The parts across the open tab's row the lift would make a split or a
    /// folder with, lit where it is, or nil when reordering between rows, so
    /// tab rows stay idle during reordering.
    private(set) var tabDropHighlight: BrowserSidebarTabDrop.Highlight? {
        get { observed(\.tabDropHighlightStorage, as: \.tabDropHighlight) }
        set { publish(newValue, into: \.tabDropHighlightStorage, as: \.tabDropHighlight) }
    }
    @ObservationIgnored private var tabDropHighlightStorage: BrowserSidebarTabDrop.Highlight?
    /// The parts a row too short across for them floats out of it, lit
    /// where the lift is, which the window's top layer draws; nil while the
    /// lift aims at no such row.
    private(set) var floatingTabDrop: BrowserSidebarTabDrop.Highlight? {
        get { observed(\.floatingTabDropStorage, as: \.floatingTabDrop) }
        set { publish(newValue, into: \.floatingTabDropStorage, as: \.floatingTabDrop) }
    }
    @ObservationIgnored private var floatingTabDropStorage: BrowserSidebarTabDrop.Highlight?
    /// What the person is told of the target the lift is over when the core
    /// refuses it there, whatever the lift carries; releasing there commits
    /// nothing.
    private(set) var constraintMessage: String? {
        get { observed(\.constraintMessageStorage, as: \.constraintMessage) }
        set { publish(newValue, into: \.constraintMessageStorage, as: \.constraintMessage) }
    }
    @ObservationIgnored private var constraintMessageStorage: String?
    /// Whether the lift has been over the page, which latches its host for the
    /// drag so its web view does not change parents repeatedly.
    private(set) var hasEnteredSplitContent: Bool {
        get { observed(\.hasEnteredSplitContentStorage, as: \.hasEnteredSplitContent) }
        set { publish(newValue, into: \.hasEnteredSplitContentStorage, as: \.hasEnteredSplitContent) }
    }
    @ObservationIgnored private var hasEnteredSplitContentStorage = false
    /// The shape the lift takes over what it aims at, or nil for a lift that
    /// keeps its own art. It changes only as the preview morphs (row <->
    /// pinned tile <-> split card) rather than on every row crossed.
    private(set) var previewShape: BrowserTabDragPreviewShape? {
        get { observed(\.previewShapeStorage, as: \.previewShape) }
        set { publish(newValue, into: \.previewShapeStorage, as: \.previewShape) }
    }
    @ObservationIgnored private var previewShapeStorage: BrowserTabDragPreviewShape?
    /// How the rows make room for the lift, as the core lays it out, or nil
    /// while it lays out none.
    @ObservationIgnored private(set) var layout: CarryLayout?
    /// Flips only when a reorder layout starts or ends, letting virtual runs
    /// avoid observing every gap movement across unrelated sections.
    private(set) var isLayoutActive: Bool {
        get { observed(\.isLayoutActiveStorage, as: \.isLayoutActive) }
        set { publish(newValue, into: \.isLayoutActiveStorage, as: \.isLayoutActive) }
    }
    @ObservationIgnored private var isLayoutActiveStorage = false
    /// Stable height of the lifted item/batch while a layout is active, so
    /// non-virtual containers never observe `layout` just for lifted height.
    private(set) var activeLiftHeight: CGFloat {
        get { observed(\.activeLiftHeightStorage, as: \.activeLiftHeight) }
        set { publish(newValue, into: \.activeLiftHeightStorage, as: \.activeLiftHeight) }
    }
    @ObservationIgnored private var activeLiftHeightStorage: CGFloat = 0
    /// How far each row steps aside: in the sidebar's list aimed into while
    /// the core lays out no room, and in a strip of the layout or a list of
    /// cards whenever the core moves its rows.
    private var shifts: [BrowserSidebarReorderItemID: CarryRowShift] {
        get { observed(\.shiftsStorage, as: \.shifts) }
        set { publish(newValue, into: \.shiftsStorage, as: \.shifts) }
    }
    @ObservationIgnored private var shiftsStorage: [BrowserSidebarReorderItemID: CarryRowShift] = [:]
    /// How far each mark drawn among a strip's rows stands from where it was
    /// drawn, by its key.
    private var markShifts: [UUID: CGSize] {
        get { observed(\.markShiftsStorage, as: \.markShifts) }
        set { publish(newValue, into: \.markShiftsStorage, as: \.markShifts) }
    }
    @ObservationIgnored private var markShiftsStorage: [UUID: CGSize] = [:]
    /// Where the insertion line stands in the list aimed into, while the core
    /// lays out no room.
    private var marker: BrowserSidebarReorderGapAnchor? {
        get { observed(\.markerStorage, as: \.marker) }
        set { publish(newValue, into: \.markerStorage, as: \.marker) }
    }
    @ObservationIgnored private var markerStorage: BrowserSidebarReorderGapAnchor?
    /// The room the list aimed into reserves for a row arriving from another,
    /// while the core lays out no room.
    private var reservation: CGFloat {
        get { observed(\.reservationStorage, as: \.reservation) }
        set { publish(newValue, into: \.reservationStorage, as: \.reservation) }
    }
    @ObservationIgnored private var reservationStorage: CGFloat = 0
    /// The tiles each Space's pinned tabs leave out and the slot they open,
    /// by Space.
    private(set) var pinSlots: [UUID: CarryPinSlots] {
        get { observed(\.pinSlotsStorage, as: \.pinSlots) }
        set { publish(newValue, into: \.pinSlotsStorage, as: \.pinSlots) }
    }
    @ObservationIgnored private var pinSlotsStorage: [UUID: CarryPinSlots] = [:]
    /// The room each section and row that asked shows while the core lays
    /// room out, and none otherwise: a view asks again as room next opens, so
    /// no slot outlives the rows it was made for.
    @ObservationIgnored private var sectionGapSlots: [SectionGapKey: SectionGapSlot] = [:]
    @ObservationIgnored private var rowGapSlots: [BrowserSidebarReorderItemID: RowGapSlot] = [:]
    @ObservationIgnored private var activeGapKey: SectionGapKey?
    @ObservationIgnored private var activeRowGapID: BrowserSidebarReorderItemID?

    /// How tall the room the core opens stands.
    private var gapHeight: CGFloat { CGFloat(layout?.gapLength ?? 0) }

    // MARK: - Actions - Showing

    /// Shows what the core answered for the carry, each part set only where
    /// it changed, or nothing for nil.
    func show(_ next: CarryState?) {
        carry = next
        let target = next?.target
        resolvedTarget = target
        openPlace = next?.gapTarget?.insertion
        splitInsertionTarget = next?.splitInsertion == nil ? nil : target
        targetedFolderID = next?.targetedFolderID
        let tabDrop = next?.tabDrop.map(BrowserSidebarTabDrop.Highlight.init)
        tabDropHighlight = tabDrop?.floating == nil ? tabDrop : nil
        floatingTabDrop = tabDrop?.floating == nil ? nil : tabDrop
        constraintMessage = next?.refusal?.placementExplanation
        hasEnteredSplitContent = next?.enteredPage ?? false
        previewShape = next?.shape.flatMap(BrowserTabDragPreviewShape.carried)
        if layout != next?.layout {
            layout = next?.layout
            showRoom()
        }
        shifts = Dictionary(
            (next?.shifts ?? []).map { (BrowserSidebarReorderItemID($0.row), $0) },
            uniquingKeysWith: { first, _ in first })
        markShifts = Dictionary(
            (next?.markShifts ?? []).map { ($0.mark, CGSize(width: $0.x, height: $0.y)) },
            uniquingKeysWith: { first, _ in first })
        marker = next?.marker?.gapAnchor
        reservation = CGFloat(next?.reservation ?? 0)
        pinSlots = Dictionary((next?.pins ?? []).map { ($0.spaceID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Opens the room the layout makes, closing it where it stood before, and
    /// lets every slot go once there is no layout.
    private func showRoom() {
        isLayoutActive = layout != nil
        activeLiftHeight = CGFloat(layout?.sourceFrame.height ?? 0)
        // A strip of the layout opens its own room, by the rows it steps aside.
        let gap = layout?.gap.flatMap { $0.holder == nil ? $0 : nil }
        let anchor = gap?.anchor.gapAnchor
        let gapKey = gap.map { SectionGapKey(spaceID: $0.spaceID, section: $0.section.reorderSection) }
        if let previous = activeGapKey, previous != gapKey {
            sectionGapSlots[previous]?.show(nil, gapHeight: 0)
        }
        activeGapKey = gapKey
        if let gapKey { sectionGapSlots[gapKey]?.show(anchor, gapHeight: gapHeight) }
        let rowID = anchor?.rowID
        if let previous = activeRowGapID, previous != rowID {
            rowGapSlots[previous]?.show((0, 0))
        }
        activeRowGapID = rowID
        if let rowID { rowGapSlots[rowID]?.show(gapSpace(beside: rowID)) }
        if layout == nil {
            sectionGapSlots = [:]
            rowGapSlots = [:]
        }
    }

    // MARK: - Actions - Room

    /// The room beside the row `itemID`, asked for while a layout is active.
    func rowGapSlot(for itemID: BrowserSidebarReorderItemID) -> RowGapSlot {
        if let existing = rowGapSlots[itemID] { return existing }
        let slot = RowGapSlot()
        slot.show(gapSpace(beside: itemID))
        rowGapSlots[itemID] = slot
        return slot
    }

    /// The room in `section` of `space`, asked for while a layout is active.
    func sectionGapSlot(
        for section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment
    ) -> SectionGapSlot {
        let key = SectionGapKey(spaceID: space.spaceID, section: section)
        if let existing = sectionGapSlots[key] { return existing }
        let slot = SectionGapSlot()
        if activeGapKey == key, layout?.gap?.holder == nil {
            slot.show(layout?.gap?.anchor.gapAnchor, gapHeight: gapHeight)
        }
        sectionGapSlots[key] = slot
        return slot
    }

    /// The room the open gap makes above and below the row `id`, in the
    /// sidebar.
    private func gapSpace(beside id: BrowserSidebarReorderItemID) -> (top: CGFloat, bottom: CGFloat) {
        guard layout?.gap?.holder == nil else { return (0, 0) }
        return switch layout?.gap?.anchor.gapAnchor.side(of: id) {
        case .before?: (gapHeight, 0)
        case .after?: (0, gapHeight)
        case nil: (0, 0)
        }
    }

    // MARK: - Actions - Stepping aside

    /// How far the row `id` of `space` steps aside for the lift, while the
    /// core lays out no room for it.
    func displacement(for id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> CGSize {
        guard sidebarInsertion(in: space) != nil, let shift = shifts[id] else { return .zero }
        return CGSize(width: shift.x, height: shift.y)
    }

    /// How far the row `id` of a strip of the layout, or the card, stands from
    /// where it was drawn, and how much longer it grows along the strip, as
    /// the core moves the strip's rows or the cards for the lift; nil for one
    /// it leaves in place.
    func step(of id: BrowserSidebarReorderItemID) -> CarryRowShift? {
        guard isLayoutActive else { return nil }
        return shifts[id]
    }

    /// How far the mark `key` among a strip's rows stands from where it was
    /// drawn.
    func markShift(of key: UUID) -> CGSize {
        markShifts[key] ?? .zero
    }

    func incomingLiftReservationHeight(
        for section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment
    ) -> CGFloat {
        guard !isLayoutActive, let insertion = sidebarInsertion(in: space), insertion.section == section.carrySection
        else { return 0 }
        return reservation
    }

    // MARK: - Actions - Marking the target

    /// The insertion line beside the row `id`, or nil where it stands beside
    /// another.
    func indicator(
        for id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment
    ) -> BrowserSidebarReorderIndicator? {
        guard let insertion = sidebarInsertion(in: space), let side = marker?.side(of: id) else { return nil }
        return BrowserSidebarReorderIndicator(side: side, flowsHorizontally: insertion.arrangement.runsAcross)
    }

    func emptySectionIndicator(
        for section: BrowserSidebarReorderSection, in space: BrowserSpaceRuntimeAssignment
    ) -> BrowserSidebarReorderIndicator? {
        guard let insertion = sidebarInsertion(in: space), insertion.section == section.carrySection,
            marker == .emptySection
        else { return nil }
        return BrowserSidebarReorderIndicator(side: .before, flowsHorizontally: section.flowsHorizontally)
    }

    func isTargetedFolder(_ folderID: UUID) -> Bool {
        targetedFolderID == folderID
    }

    /// Whether the lift is over the place that saves it, where it would be
    /// taken.
    var aimsAtSaving: Bool {
        guard case .carryOnSaved = resolvedTarget else { return false }
        return constraintMessage == nil
    }

    /// Whether the lift is aimed into `space`'s pinned tiles, where it
    /// would be taken.
    func aimsIntoPins(of space: BrowserSpaceRuntimeAssignment) -> Bool {
        guard let insertion = resolvedTarget?.insertion else { return false }
        return insertion.spaceID == space.spaceID && !insertion.arrangement.givesWay
            && !insertion.arrangement.holdsCards && constraintMessage == nil
    }

    /// The landing among the rows of a list of `space`'s sidebar the lift
    /// aims at, or nil while it aims elsewhere.
    private func sidebarInsertion(in space: BrowserSpaceRuntimeAssignment) -> CarryInsert? {
        guard let insertion = resolvedTarget?.insertion, insertion.spaceID == space.spaceID, insertion.holder == nil
        else { return nil }
        return insertion
    }
}

extension BrowserSidebarCarryPicture: BrowserStoreFirstObservable {}

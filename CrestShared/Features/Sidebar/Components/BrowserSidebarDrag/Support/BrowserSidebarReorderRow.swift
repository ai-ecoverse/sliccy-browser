import CoreGraphics
import Foundation

/// A measured reorderable row. Frames are reported in global coordinates so rows
/// in different branches of the sidebar can be compared against one pointer.
struct BrowserSidebarReorderRow: Equatable, Sendable {
    // MARK: - Variables

    let id: BrowserSidebarReorderItemID

    /// The Space whose run this row stands in.
    ///
    /// A section says only which run it is — `.tabs(placement: .pinned, …)` is
    /// *a* pinned grid, not whose. One reorder state serves every sidebar its
    /// store puts on screen, and more than one of them registers rows at a
    /// time: macOS opens several windows onto the same session, and every
    /// sidebar's Space pager keeps the pages either side of the visible one
    /// alive so a swipe can already show them. Rows from all of those land in
    /// one registry.
    ///
    /// Without the Space they land indistinguishably, and a drag then orders
    /// itself among rows nobody is dragging: insertion counts a neighbouring
    /// Space's tiles as already passed, and the pinned cap counts them as
    /// already filled — which is a grid that silently refuses every incoming
    /// pin while looking half empty.
    let space: BrowserSpaceRuntimeAssignment

    let section: BrowserSidebarReorderSection
    let frame: CGRect
    /// Member frames can start a lift; their container remains the insertion slot.
    var parentItemID: BrowserSidebarReorderItemID? = nil
    /// The strip of the layout that drew the row, or nil for a sidebar's.
    var holder: UUID? = nil
    /// How the row's holder lays it out, or nil for as its section stands
    /// in a sidebar.
    var arrangement: CarryArrangement? = nil

    var usesGridOrdering: Bool {
        section.usesGridOrdering
    }

    /// How the row's holder lays it out.
    var carryArrangement: CarryArrangement { arrangement ?? section.arrangement }

    // MARK: - Actions - Moving

    /// The same row, drawn at `frame`.
    func placed(at frame: CGRect) -> Self {
        Self(
            id: id, space: space, section: section, frame: frame, parentItemID: parentItemID, holder: holder,
            arrangement: arrangement)
    }

    // MARK: - Actions - Carrying

    /// The row as the core reads it: in view where `shown`, and scrolling in
    /// the region `scrollRegionID` names, or still for nil.
    func carryRow(shown: Bool, scrollRegionID: UUID?) -> CarryRow {
        CarryRow(
            key: id.key, spaceID: space.spaceID, section: section.carrySection, frame: LayoutFrame(frame),
            parent: parentItemID?.key, scrollRegionID: scrollRegionID, shown: shown, holder: holder,
            arrangement: carryArrangement)
    }
}

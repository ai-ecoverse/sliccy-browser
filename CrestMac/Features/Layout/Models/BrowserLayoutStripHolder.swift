import SwiftUI

/// A strip of the layout's open tabs as a holder of rows in the window's
/// shared carry: the strip that drew them, how it lays them out, the room it
/// leaves between them, and the Space they stand in. Its chips register
/// through it as rows, its lists as zones and the line between its lists as
/// a mark, so a lift from the strip goes through the sidebar's carry, a lift
/// from anywhere aims into it, and the strip draws what the core answers.
@MainActor
struct BrowserLayoutStripHolder {
    // MARK: - Types

    /// What a chip of the strip stands for in the carry: the item pulling
    /// it lifts, the list it stands in, and the row it is drawn inside.
    struct Source: Equatable, Sendable {
        let item: BrowserSidebarReorderItem
        let section: BrowserSidebarReorderSection
        var parentItemID: BrowserSidebarReorderItemID?
    }

    // MARK: - Variables

    /// The strip, as the core names the holder of its rows, and the scroll
    /// viewport its chips show through.
    let id: UUID
    /// How the strip lays its chips out: across a bar or down a rail.
    let arrangement: CarryArrangement
    /// The room between two chips along the strip.
    let spacing: CGFloat
    /// How long a chip carried in from elsewhere stands along the strip.
    let arrivingLength: CGFloat
    let space: SpaceModel
    let reorder: BrowserSidebarReorderContext
    /// Whether the strip takes part in the carry: the shown Space's page,
    /// outside the editor.
    let isActive: Bool
    /// The edge of the window the strip's bar or side stands along, from
    /// which the parts of a chip too short for them float inward, or nil
    /// outside one.
    let edge: LayoutEdge?

    var state: BrowserSidebarReorderState { reorder.state }

    var assignment: BrowserSpaceRuntimeAssignment { BrowserSpaceRuntimeAssignment(space: space) }

    // MARK: - Actions - Reading

    /// The row the carry knows `row` as: a tab's, a split's or a folder's.
    static func itemID(of row: SidebarRow) -> BrowserSidebarReorderItemID {
        BrowserSidebarReorderItemID(CarryRowId(kind: row.kind, id: row.id))
    }

    /// What `row`'s chip stands for, as the Space lists it now: a folder
    /// whole, a split as the run of its members, or a tab in its list.
    func source(of row: SidebarRow) -> Source? {
        let profileID = space.profileID
        if let folder = space.folders.model(row.id) {
            return Source(
                item: .folder(BrowserFolderDragItem(folderID: folder.id, spaceID: space.id, profileID: profileID)),
                section: folder.reorderSection)
        }
        let members = space.splitMembers(of: row.id)
        if let first = members.first {
            let split = BrowserSplitGroupDragItem(
                groupID: row.id, spaceID: space.id, profileID: profileID, memberTabIDs: members.map(\.id))
            return Source(
                item: .splitGroup(split), section: .tabs(placement: first.placement, folderID: first.folderID))
        }
        return row.members.first.flatMap(source(ofTab:))
    }

    /// What the chip of the tab `tabID` stands for: the tab in its list,
    /// inside the split that shows it, if any.
    func source(ofTab tabID: UUID) -> Source? {
        guard let tab = space.shownTab(tabID) else { return nil }
        return Source(
            item: .tab(BrowserTabDragItem(tabID: tab.id, spaceID: space.id, profileID: space.profileID)),
            section: .tabs(placement: tab.placement, folderID: tab.folderID),
            parentItemID: space.shownSplit(containing: tab.id).map(BrowserSidebarReorderItemID.splitGroup))
    }

    /// The list the open folder `folderID` shows on its band.
    func band(of folderID: UUID) -> BrowserSidebarReorderSection? {
        space.folders.model(folderID).map { .tabs(placement: $0.location, folderID: $0.id) }
    }

    /// Whether the row `id` is out of sight: carried, or waiting for the
    /// lift landing on it.
    func hides(_ id: BrowserSidebarReorderItemID) -> Bool {
        isActive && state.hidesRow(id, in: assignment)
    }

    /// The parts the lift lights across the row `id`, if it aims at them.
    func parts(of id: BrowserSidebarReorderItemID) -> BrowserSidebarTabDrop.Highlight? {
        guard isActive, let highlight = state.picture.tabDropHighlight, highlight.rowID == id else { return nil }
        return highlight
    }

    /// Whether the lift lands inside the closed folder `folderID`.
    func takesInto(_ folderID: UUID) -> Bool {
        isActive && state.picture.isTargetedFolder(folderID)
    }

    // MARK: - Actions - Measuring

    /// Where a chip, list or mark drawn at `frame` stands in the strip's
    /// line: half the room between chips further either end, so the chips
    /// of a line meet, and a chip's room closes with the room after it.
    func slot(_ frame: CGRect) -> CGRect {
        arrangement.runsAcross
            ? frame.insetBy(dx: -spacing / 2, dy: 0) : frame.insetBy(dx: 0, dy: -spacing / 2)
    }

    /// The row `source` stands for, drawn at `frame`, as the strip
    /// registers it.
    func row(_ source: Source, at frame: CGRect) -> BrowserSidebarReorderRow {
        BrowserSidebarReorderRow(
            id: source.item.id, space: assignment, section: source.section, frame: slot(frame),
            parentItemID: source.parentItemID, holder: id, arrangement: arrangement)
    }

    /// The zone `target` drawn at `frame`, as the strip registers it.
    func zone(_ target: BrowserSidebarReorderZone.Target, at frame: CGRect) -> BrowserSidebarReorderZone {
        BrowserSidebarReorderZone(
            target: target, frame: slot(frame), space: assignment, holder: id, arrangement: arrangement,
            arrivingLength: arrivingLength)
    }

    /// The mark `key` drawn at `frame`, as the strip registers it.
    func mark(_ key: UUID, at frame: CGRect) -> CarryMark {
        CarryMark(key: key, spaceID: space.id, frame: LayoutFrame(frame), holder: id, arrangement: arrangement)
    }

    // MARK: - Actions - Moving

    /// How far the row `id` stands aside along the strip, as the core lays
    /// the carry out.
    func offset(of id: BrowserSidebarReorderItemID) -> CGSize {
        guard isActive, let shift = state.picture.step(of: id) else { return .zero }
        return CGSize(width: shift.x, height: shift.y)
    }

    /// How far the band of the open folder `id` reaches past where it is
    /// drawn at each end, over the room the rows around it make.
    func reach(ofBand id: BrowserSidebarReorderItemID) -> EdgeInsets {
        guard isActive, let shift = state.picture.step(of: id) else { return EdgeInsets() }
        let along = CGFloat(arrangement.runsAcross ? shift.x : shift.y)
        let grows = CGFloat(shift.grows)
        return arrangement.runsAcross
            ? EdgeInsets(top: 0, leading: -along, bottom: 0, trailing: along + grows)
            : EdgeInsets(top: -along, leading: 0, bottom: along + grows, trailing: 0)
    }
}

extension EnvironmentValues {
    /// The strip of open tabs a chip is drawn in, which registers it in the
    /// window's shared carry, or nil outside one.
    @Entry var browserLayoutStripHolder: BrowserLayoutStripHolder? = nil
    /// The edge of the window the bar or side a piece is drawn in stands
    /// along, or nil outside one.
    @Entry var browserLayoutEdge: LayoutEdge? = nil
    /// Whether the side a piece is drawn in is a rail of icons.
    @Entry var browserLayoutIsRail = false
}

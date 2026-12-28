import SwiftUI

/// The cards of one list a lift moves among, as the list lays them out: every
/// one the same size, side by side in lines that wrap down, or in one line
/// across. The registry
/// works out where each stands from where the list does, those a lazy list has
/// not made yet included.
struct BrowserSidebarReorderCards: Equatable {
    // MARK: - Variables

    let section: BrowserSidebarReorderSection
    let space: BrowserSpaceRuntimeAssignment
    /// How the cards give way to a lift.
    let arrangement: CarryArrangement
    /// How many cards a line holds, how tall each is and how far apart they
    /// stand.
    let tiles: CarryTiles
    private let itemIDs: [BrowserSidebarReorderItemID]
    /// The tabs of each split, by the split's card.
    private let splitTabs: [BrowserSidebarReorderItemID: [BrowserSidebarReorderItemID]]

    /// How far a line of cards stands from the one above it.
    var lineStride: CGFloat { CGFloat(tiles.tileHeight + tiles.tileSpacing) }

    // MARK: - Initializers

    /// The cards of `items`, in order, in the list `section` of `space`.
    init(
        _ items: [BrowserSidebarListItem], in section: BrowserSidebarReorderSection,
        of space: BrowserSpaceRuntimeAssignment, arrangement: CarryArrangement, tiles: CarryTiles
    ) {
        self.section = section
        self.space = space
        self.arrangement = arrangement
        self.tiles = tiles
        itemIDs = items.map(\.id)
        var splitTabs: [BrowserSidebarReorderItemID: [BrowserSidebarReorderItemID]] = [:]
        for item in items {
            if case .split(_, let members) = item.content { splitTabs[item.id] = members.map { .tab($0.id) } }
        }
        self.splitTabs = splitTabs
    }

    // MARK: - Actions - Measuring

    /// The cards as the registry keeps them, in a list at `frame` in the
    /// scroll region `scrollRegionID` names.
    func run(
        id: UUID, at frame: CGRect, scrollRegionID: UUID?, readsRightToLeft: Bool
    ) -> BrowserSidebarReorderGeometry.VirtualRowRun {
        BrowserSidebarReorderGeometry.VirtualRowRun(
            id: id, space: space, section: section, scrollRegionID: scrollRegionID, frame: frame,
            rowStride: lineStride, itemIDs: itemIDs,
            itemIndexByID: Dictionary(
                itemIDs.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first }),
            visibleIndices: itemIDs.indices, arrangement: arrangement, tiles: tiles, splitTabs: splitTabs,
            readsRightToLeft: readsRightToLeft)
    }

    /// The list at `frame` as the place a lift aims at. One with no card yet
    /// keeps the room of the first.
    func zone(at frame: CGRect, supportsTouch: Bool) -> BrowserSidebarReorderZone {
        BrowserSidebarReorderZone(
            target: .section(section), frame: frame, minimumHeight: CGFloat(tiles.tileHeight),
            supportsTouch: supportsTouch, space: space, arrangement: arrangement, tiles: tiles)
    }

    // MARK: - Actions - Making room

    /// The room the cards need beyond what the list draws for the place `lift`
    /// keeps open at `place`, for a lift that came from elsewhere: a line under
    /// cards that fill their last one, or a card's width after one line across.
    func roomNeeded(for place: CarryInsert?, of lift: BrowserSidebarReorderState.Lift?) -> EdgeInsets {
        var room = EdgeInsets()
        guard let place, let lift, place.section == section.carrySection, place.spaceID == space.spaceID,
            place.arrangement == arrangement, !itemIDs.contains(where: lift.rowIDs.contains)
        else { return room }
        if let run = tiles.run, run.isAcross {
            room.trailing = itemIDs.isEmpty ? 0 : CGFloat(run.tileWidth + run.spacing)
        } else if itemIDs.count % max(tiles.preferredColumns, 1) == 0 {
            room.bottom = lineStride
        }
        return room
    }
}

extension CarryTiles {
    /// How many tiles a line of `count` holds: all of them in one line across.
    func columnCount(of count: Int) -> Int {
        max(run?.isAcross == true ? count : preferredColumns, 1)
    }
}

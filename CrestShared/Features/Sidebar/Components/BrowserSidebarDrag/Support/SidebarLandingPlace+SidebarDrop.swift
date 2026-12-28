import Foundation

extension SidebarListGap {
    // MARK: - Variables

    /// The other Space whose list the drop lands in, which the window lays
    /// out beside the lift's own and never follows it to.
    var receivingSpaceID: UUID? { spaceID }

    /// A gap in a list follows the lift to no Space.
    var followedSpaceID: UUID? { nil }
}

extension SidebarSpaceTile {
    // MARK: - Variables

    var receivingSpaceID: UUID? { nil }

    /// The Space the drop moves the lift to, which the window follows when
    /// it shows the lift's Space.
    var followedSpaceID: UUID? { spaceID }
}

extension SidebarSplitSlot {
    // MARK: - Variables

    var receivingSpaceID: UUID? { nil }

    var followedSpaceID: UUID? { nil }
}

extension SidebarTabCentre {
    // MARK: - Variables

    var receivingSpaceID: UUID? { nil }

    var followedSpaceID: UUID? { nil }
}

extension SidebarTabSide {
    // MARK: - Variables

    var receivingSpaceID: UUID? { nil }

    var followedSpaceID: UUID? { nil }
}

extension SidebarLandingPlace {
    // MARK: - Variables

    /// The other Space whose list the drop lands in, beside the lift's own,
    /// or nil for one in the lift's Space or in no list.
    var receivingSpaceID: UUID? {
        switch self {
        case .sidebarListGap(let place): place.receivingSpaceID
        case .sidebarSpaceTile(let place): place.receivingSpaceID
        case .sidebarSplitSlot(let place): place.receivingSpaceID
        case .sidebarTabCentre(let place): place.receivingSpaceID
        case .sidebarTabSide(let place): place.receivingSpaceID
        }
    }

    /// The Space the drop moves the lift to through its segment, or nil.
    var followedSpaceID: UUID? {
        switch self {
        case .sidebarListGap(let place): place.followedSpaceID
        case .sidebarSpaceTile(let place): place.followedSpaceID
        case .sidebarSplitSlot(let place): place.followedSpaceID
        case .sidebarTabCentre(let place): place.followedSpaceID
        case .sidebarTabSide(let place): place.followedSpaceID
        }
    }
}

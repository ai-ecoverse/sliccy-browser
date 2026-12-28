import SwiftUI

/// Something a layout stands in the Space's page by itself: its pinned
/// extensions, or what it places among the Space's own pieces. It shows the
/// page's Space, on a page a swipe slides in as on the one the window shows,
/// whose alone takes input.
struct BrowserLayoutSpaceItem: View {
    // MARK: - Variables

    let space: SpaceModel
    let item: LayoutItem
    let parts: BrowserLayoutSpaceParts
    let isShown: Bool

    // MARK: - Actions - Presentation

    var body: some View {
        if let side = parts.side {
            BrowserLayoutSideItem(
                item: item, side: side, isTitleRow: false,
                context: parts.context.standing(on: .init(space: space, isShown: isShown))
            )
            .modifier(SpaceSidebarBandPart(id: .item(BrowserLayoutPlan.identity(item)), sharing: sharing, space: space))
            .allowsHitTesting(isShown && !parts.isPicture)
        }
    }

    /// How far a group's Spaces show the item alike: as far as each of its
    /// pieces.
    private var sharing: SpaceSidebarBands.Sharing {
        BrowserLayoutPlan.pieces(in: item).map { BrowserLayoutRole($0.kind.role).sharing }.min() ?? .group
    }
}

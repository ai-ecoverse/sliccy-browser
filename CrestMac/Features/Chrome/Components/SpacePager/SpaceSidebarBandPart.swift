import SwiftUI

/// Tells the pager where a part of `space`'s page lies in it, and how far
/// the Spaces of its group show it alike.
struct SpaceSidebarBandPart: ViewModifier {
    // MARK: - Variables

    let id: SpaceSidebarBands.PartID
    let sharing: SpaceSidebarBands.Sharing
    let space: SpaceModel

    @Environment(\.spaceSidebarBands) private var bands

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(SpaceSidebarBands.page))
            } action: {
                bands?.record($0, of: id, sharing: sharing, for: space.id)
            }
            .onDisappear { bands?.forget(id, for: space.id) }
    }
}

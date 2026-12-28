import SwiftUI

/// Registers where a page lays out its Space's sidebar as a column the drag
/// can aim at, inside the viewport it is shown through. A window's sidebar
/// shows one such page at a time, its neighbours kept beside the viewport;
/// the Space manager lays every Space's page out side by side, and a lift
/// over any of them reorders or lands in that Space's rows.
struct BrowserSidebarReorderColumnModifier: ViewModifier {
    let space: BrowserSpaceRuntimeAssignment
    let state: BrowserSidebarReorderState

    /// Identity for this registration: a Space's page can be drawn by more
    /// than one view at a time while a pager moves.
    @State private var identity = UUID()
    @Environment(\.browserSidebarDropViewportID) private var sidebarViewportID

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
            } action: { frame in
                state.geometry.register(column: frame, of: space, sidebarViewportID: sidebarViewportID, for: identity)
            }
            .onDisappear { state.geometry.removeColumn(for: identity) }
    }
}

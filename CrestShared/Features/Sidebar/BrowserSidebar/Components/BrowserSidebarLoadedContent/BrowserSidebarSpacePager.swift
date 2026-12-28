import SwiftUI

/// The Space strip every sidebar is built around, and the one thing to show
/// when there are no Spaces to strip.
///
/// Both shells wire the pager the same way — the same Spaces, the same
/// selection, the same lock while a drag is in flight — and differ only in the
/// page they draw inside it and the chrome they wrap around it. So the wiring
/// lives here and the page arrives as a builder.
struct BrowserSidebarSpacePager<Page: View>: View {
    let context: BrowserSidebarContext
    /// What every page draws beyond its own Space; see
    /// `BrowserSpacePagerPages`.
    var pagesKey: Int? = nil
    @ViewBuilder let page: (SpaceModel, Bool) -> Page

    @State private var dropViewportID = UUID()
    /// Holds `pagesKey` where the pager follows it.
    @State private var pages = BrowserSpacePagerPages()

    var body: some View {
        if context.availableSpaces.isEmpty {
            ContentUnavailableView("No Spaces", systemImage: "square.grid.2x2")
        } else {
            BrowserSpacePager(
                pages: pages,
                spaces: context.availableSpaces,
                selectedSpaceID: context.browser.selectedSpaceID,
                isInteractionLocked: isInteractionLocked,
                spaceStep: context.browser.spaceStep,
                selectSpace: { spaceID in
                    context.selectSpace(spaceID)
                    return context.browser.selectedSpaceID
                },
                content: { space, isSelected in
                    page(space, isSelected)
                        .environment(\.browserSidebarDropViewportID, dropViewportID)
                }
            )
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
            } action: { frame in
                context.sidebarInteraction.sidebarReorderState.geometry.register(
                    sidebarViewport: frame, for: dropViewportID)
            }
            .onDisappear {
                context.sidebarInteraction.sidebarReorderState.geometry.removeSidebarViewport(for: dropViewportID)
            }
            .onChange(of: pagesKey, initial: true) { _, key in
                pages.key = key
            }
        }
    }

    /// Any lift in the sidebar, by pointer or touch, stops the pager: paging
    /// under it would move the rows the drop is aimed at.
    private var isInteractionLocked: Bool {
        context.sidebarInteraction.ownsHorizontalAxis
    }
}

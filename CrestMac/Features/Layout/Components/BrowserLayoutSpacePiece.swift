import SwiftUI

/// One of the Space's own pieces down a wide side, apart from the Space
/// pager: the sidebar's own pinned tabs, or its title over its tabs, saved
/// and open, drawn as the sidebar draws them. The layout editor's picture
/// of one takes no input.
struct BrowserLayoutSpacePiece: View {
    // MARK: - Static Variables

    /// How far the Space's title stands from the side's gap under the
    /// pinned tabs: as far below them as the sidebar keeps it.
    private static let underPinnedTabs = BrowserSidebarMetrics.pinnedTabsBottomGap - BrowserLayoutPlan.blockGap

    // MARK: - Variables

    let piece: LayoutPiece
    let context: BrowserLayoutPieceContext
    /// Whether the piece stands in the window, rather than in the layout
    /// editor's picture of it.
    let takesInput: Bool

    @Namespace private var tabPromotion
    /// A tab preview no window hosts, so resting on a tab in the picture
    /// shows no card.
    @State private var quietPreview = BrowserTabPreviewState()
    /// What the picture's rows register and draw of the selection, apart
    /// from the window's sidebar, so they never stand in for its rows.
    @State private var pictureInteraction = BrowserSidebarInteractionState.detached()

    /// What the page reads of the sidebar: the window's, or in the editor's
    /// picture, the picture's own state over the window's store.
    private var sidebar: BrowserSidebarContext {
        var sidebar = context.sidebar
        if !takesInput { sidebar.sidebarInteraction = pictureInteraction }
        return sidebar
    }

    // MARK: - Actions - Presentation

    var body: some View {
        if let space = context.model.browser.shownSpace {
            if piece.kind.role.countsTabRows {
                // The tabs take what the side has left, the Space's title as
                // far below the pinned tabs as the sidebar keeps it, and at
                // the top of the page where they stand in another side.
                page(space)
                    .frame(minHeight: 120)
                    .padding(.top, context.plan.followsPinnedTabs(piece) ? Self.underPinnedTabs : 0)
                    // The page keeps its own inset from the side's edges,
                    // where the piece stands in from them.
                    .padding(.horizontal, -BrowserLayoutPlan.sideInset)
            } else {
                // The pinned tabs at their own height, in a piece as tall as
                // their grid.
                page(space)
                    .fixedSize(horizontal: false, vertical: true)
                    // The section keeps its room above and below the tiles
                    // itself, which the side's gaps stand for here, so the
                    // grid fills the piece rather than centring in it.
                    .padding(.top, -BrowserSidebarMetrics.topSectionGap)
                    .padding(.bottom, -BrowserSidebarMetrics.pinnedTabsBottomGap)
                    .padding(.horizontal, -BrowserLayoutPlan.sideInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    // The layout editor's plate holds the tiles inside it.
                    .padding(takesInput ? 0 : BrowserLayoutPlan.tileInset)
            }
        }
    }

    @ViewBuilder private func page(_ space: SpaceModel) -> some View {
        let page = BrowserSidebarSpacePage(
            space: space,
            isSelected: true,
            context: sidebar,
            pages: context.model.pages,
            openNewTab: context.model.openNewTab,
            commandSurfaceNamespace: context.commandSurfaceNamespace,
            tabPromotionNamespace: tabPromotion
        )
        .environment(
            \.browserLayoutSpaceParts,
            BrowserLayoutSpaceParts(alone: piece, context: context, isPicture: !takesInput))
        if takesInput {
            page
        } else {
            page
                .environment(\.browserTabPreviewState, quietPreview)
                .environment(pictureInteraction)
                .allowsHitTesting(false)
        }
    }
}

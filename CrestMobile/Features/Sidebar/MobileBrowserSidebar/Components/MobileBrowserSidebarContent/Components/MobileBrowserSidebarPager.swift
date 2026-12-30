import SwiftUI

struct MobileBrowserSidebarPager: View {
    // MARK: - Variables

    let configuration: MobileBrowserSidebarContentConfiguration

    @Environment(\.browserSidebarEdge) private var sidebarEdge
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.mobileSideArrangement) private var arrangement

    // MARK: - Actions - Presentation

    var body: some View {
        GeometryReader { geometry in
            BrowserSidebarSpacePager(context: configuration.context) { space, isSelected in
                if let arrangement, arrangement.isRail {
                    MobileLayoutRailPage(
                        space: space, isSelected: isSelected, items: arrangement.parts.body, grid: arrangement.grid,
                        context: arrangement.pieces)
                } else {
                    MobileBrowserSidebarSpaceSurface(
                        configuration: configuration, space: space, isSelected: isSelected)
                }
            }
            .environment(\.browserListInnerEdges, innerEdges(beside: geometry.safeAreaInsets))
            // The lists scroll on beneath the chrome. Its refusal label hangs
            // below its bounds, over the pages, and takes no hits.
            .safeAreaInset(edge: .top, spacing: 0) {
                MobileBrowserSidebarChrome(configuration: configuration)
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(MobileListCover())
            }
        }
        .background {
            if configuration.showsPageBackdrop {
                SpaceBackdropBlend(
                    spaces: configuration.context.availableSpaces,
                    selectedSpace: configuration.context.browser.shownSpace
                ) { space in
                    if let space {
                        BrowserSpaceBannerBackground(look: space.chosen)
                    } else {
                        Color(uiColor: .systemBackground)
                    }
                }
                .ignoresSafeArea()
            }
        }
    }

    // MARK: - Actions - Measuring

    /// The sides on which the lists end inside the window: where the device's
    /// own controls stand beside them, and where a docked sidebar meets the
    /// page.
    private func innerEdges(beside insets: EdgeInsets) -> HorizontalEdge.Set {
        var edges: HorizontalEdge.Set = []
        if insets.leading > 0 { edges.insert(.leading) }
        if insets.trailing > 0 { edges.insert(.trailing) }
        guard configuration.sidebarIsDocked, !configuration.showsPageBackdrop else { return edges }
        let edge =
            sidebarEdge
            ?? BrowserChromeAppearance.sidebarEdge(
                onRight: BrowserDeviceAppearanceStore.shared.sidebarOnRight, in: layoutDirection)
        edges.insert(edge == .leading ? .trailing : .leading)
        return edges
    }
}

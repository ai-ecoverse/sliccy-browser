import SwiftUI

/// The tabs that open beside the page of a phone on its side: a list of their
/// own on the Space's colors, over the edge of the page.
struct MobileSideTabsPanel<TabList: View>: View {
    // MARK: - Variables

    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    /// Draws the list, given a namespace for its chrome and one for its tabs.
    /// The tab viewer under the page lists the same tabs, and two lists in one
    /// namespace fight over their rows.
    @ViewBuilder let list: (_ chrome: Namespace.ID, _ tabs: Namespace.ID) -> TabList

    @Namespace private var chromeNamespace
    @Namespace private var tabsNamespace
    /// The cards and the Space pager of this list, apart from the tab
    /// viewer's.
    @State private var preview = BrowserTabPreviewState()
    @State private var pagerPresentation = SpacePagerPresentation()

    // MARK: - Actions - Drawing

    var body: some View {
        list(chromeNamespace, tabsNamespace)
            .environment(\.browserTabPreviewState, preview)
            .environment(\.spacePagerPresentation, pagerPresentation)
            .overlay {
                MobileTabPreviewLayer(preview: preview, pages: pages, spaceAccess: spaceAccess)
            }
            .frame(width: MobileSideLayout.tabsWidth)
            .frame(maxHeight: .infinity)
            .clipShape(.rect(cornerRadius: MobileSideLayout.tabsCornerRadius, style: .continuous))
            .crestElevation(.panel)
    }
}

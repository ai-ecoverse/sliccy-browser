import SwiftUI

struct MobileBrowserSidebarSpaceContent: View {
    let configuration: MobileBrowserSidebarContentConfiguration
    let space: SpaceModel

    var body: some View {
        if configuration.utilityPresentationStyle == .inline,
            let utilitySurface = configuration.context.utilityPresentation.surface
        {
            // The Space's Library in place of its tabs, as on the Mac. A Space
            // beside the shown one draws its own too, so a swipe between
            // Spaces carries their Libraries as it carries their tabs.
            VStack(spacing: 0) {
                MobileLibraryHeader(
                    surface: utilitySurface,
                    space: space,
                    choose: configuration.context.utilityPresentation.present,
                    open: { _ in showSettings() }
                )
                .padding(.horizontal, BrowserSidebarMetrics.layerInset)
                .padding(.top, CrestSpacing.small)
                .padding(.bottom, CrestSpacing.extraExtraSmall)

                BrowserUtilityListContent(
                    surface: utilitySurface,
                    space: space,
                    browser: configuration.context.browser,
                    downloads: configuration.context.pageAccess.downloadCenter
                        .items(for: space.profileID),
                    searchText: configuration.context.utilitySearchText
                        .wrappedValue,
                    filter: .everything,
                    actions: configuration.context.utilityActions,
                    dismissOnBlankSpace:
                        configuration.context.dismissUtilityOnBlankSpace,
                    favicons: configuration.context.browser.core.state.favicons,
                    // Rows or tiles, as the search's switch has them.
                    layout: BrowserDeviceAppearanceStore.shared.libraryLayout
                )
                .modifier(MobileUtilityListLoadingCover())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            MobileBrowserSpacePage(
                space: space,
                browser: configuration.context.browser,
                pages: configuration.pages,
                spaceAccess: configuration.context.spaceAccess,
                capabilities: configuration.context.capabilities,
                tabPromotionNamespace: configuration.tabPromotionNamespace,
                selectTab: configuration.selectTab,
                openNewTab: configuration.openNewTab,
                showHistory: { [actions = configuration.context.chromeActions] in
                    actions.presentHistory(BrowserSpaceRuntimeAssignment(space: space))
                },
                showPasswords: showPasswords,
                showSettings: showSettings,
                closePrivateBrowsing: configuration.closePrivateBrowsing,
                compactPageIsFullyPresented:
                    configuration.compactPageIsFullyPresented,
                listIsOnScreen: configuration.listIsOnScreen
            )
        }
    }

    private func showPasswords() {
        configuration.context.chromeActions.presentPasswords?()
    }

    private func showSettings() {
        configuration.context.chromeActions.presentSpaceSettings(BrowserSpaceRuntimeAssignment(space: space))
    }
}

import SwiftUI

extension MobileBrowserRootContent {
    /// The browser in a narrow window: the tab viewer, with the page over it.
    func compactSurface(_ commandContext: MobileBrowserCommandContext) -> some View {
        MobileCompactBrowserSurface(
            compactShowsPage: navigation.compactShowsPage,
            isPagePresented: compactPagePresentation,
            usesDockedDetailPresentation:
                navigation.regularSidebarIsDocked,
            sidebarPresentation: navigation.regularSidebarPresentation,
            preferredSidebarWidth: model.sidebarWidthBinding,
            space: browser.shownSpace,
            spaces: browser.availableSpaces,
            reduceTransparency: reduceTransparency,
            layoutDirection: layoutDirection,
            usesBorderlessFloatingPageFrame:
                usesBorderlessPageFrame,
            isStartPage: showsStartPage,
            hasActivePage: model.selectedPage != nil,
            completedNavigationCount:
                model.selectedPage?.completedNavigationCount ?? 0,
            hasSelectedSpace: browser.shownSpace != nil,
            selectedPage: model.selectedPage,
            showSidebar: showRegularSidebar,
            restoreSidebar: restoreCompactSidebar,
            ignoresKeyboardRoom: keyboard.leavesRoomBehind(inWindowOf: availableRootSize),
            buttonsRoom: model.windowGeometry.buttonsRoom(
                sidebarOnRight: BrowserDeviceAppearanceStore.shared.sidebarOnRight, in: layoutDirection),
            handlePageInteraction: navigation.handleRegularPageInteraction,
            commitSidebarWidth: commitRegularSidebarWidth,
            dockedSidebar: MobileBrowserSidebarSurface(
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess,
                utilityPresentationStyle: .sheet,
                showsPageBackdrop: true,
                reservesBottomChromeInset: true,
                presentsSelectedSpacePage: false,
                sidebarToggleAction: .undock,
                usesNativeNavigationTransition: true,
                compactChromeNamespace: compactChromeNamespace,
                commandPaletteHandoff: .neither,
                tabPromotionNamespace: tabPromotionNamespace,
                address: model.addressBinding,
                isAddressEditing: $isAddressEditing,
                activateAddress: openLocation,
                selectTab: selectTab,
                presentSettings: model.openSettings,
                submitAddress: submitAddress,
                openURL: openURL,
                openNewTab: beginNewTab,
                showsBottomSpaceSwitcher:
                    navigation.compactTabViewerChromeIsVisible && !quickWindowTakesBottomControls,
                compactPageIsFullyPresented:
                    navigation.compactPageIsFullyPresented,
                listIsOnScreen: !navigation.compactShowsPage,
                togglePrivateBrowsing: togglePrivateBrowsing,
                closePrivateBrowsing: closePrivateBrowsing,
                toggleSidebar: toggleCompactSidebar,
                showsSidebarToggle: allowsFloatingSidebar && !quickWindowTakesBottomControls,
                sidebarIsPresented: true,
                sidebarIsDocked: true,
                utilityPresentation: navigation.utilityPresentation,
                outsideLinkCount: navigation.outsideLinkCount
            )
            .transaction(value: quickWindowTakesBottomControls) {
                // The controls fade as the Quick Window arrives. It brings
                // them back with its own motion as it goes.
                guard quickWindowTakesBottomControls else { return }
                $0.animation = CrestMotion.quickPeekEntrance.unlessReducingMotion(reduceMotion)
            }
            .overlay {
                MobileTabPreviewLayer(
                    preview: sidebarInteraction.tabPreview, pages: pages, spaceAccess: spaceAccess)
            },
            floatingSidebar: MobileBrowserSidebarSurface(
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess,
                utilityPresentationStyle: .inline,
                showsPageBackdrop: false,
                reservesBottomChromeInset: false,
                presentsSelectedSpacePage: true,
                sidebarToggleAction: .dock,
                usesNativeNavigationTransition: false,
                compactChromeNamespace: compactChromeNamespace,
                commandPaletteHandoff: .neither,
                tabPromotionNamespace: tabPromotionNamespace,
                address: model.addressBinding,
                isAddressEditing: $isAddressEditing,
                activateAddress: nil,
                selectTab: selectTab,
                presentSettings: model.openSettings,
                submitAddress: submitAddress,
                openURL: openURL,
                openNewTab: beginNewTab,
                showsBottomSpaceSwitcher: true,
                compactPageIsFullyPresented: false,
                // The tab viewer counts as docked, though this list is not
                // out over it.
                listIsOnScreen: navigation.compactSidebarPresentation == .floating,
                togglePrivateBrowsing: togglePrivateBrowsing,
                closePrivateBrowsing: closePrivateBrowsing,
                toggleSidebar: toggleCompactSidebar,
                showsSidebarToggle: true,
                sidebarIsPresented:
                    navigation.compactSidebarPresentation.showsSidebar,
                sidebarIsDocked: false,
                utilityPresentation: navigation.utilityPresentation,
                outsideLinkCount: navigation.outsideLinkCount
            )
            // The floating sidebar over a phone's page has cards of its
            // own, so the tab viewer's, under the page, never draws one.
            .environment(\.browserTabPreviewState, floatingSidebarPreview)
            .overlay {
                MobileTabPreviewLayer(preview: floatingSidebarPreview, pages: pages, spaceAccess: spaceAccess)
            }
            .modifier(
                BrowserPlatformObservedTapModifier(claimsTaps: true) {
                    navigation.handleRegularSidebarInteraction()
                }
            )
            // Never zero: this rides over the rows, and a drag that begins
            // on touch-down takes the press the reorder lift needs.
            .simultaneousGesture(
                DragGesture(
                    minimumDistance: MobileBrowserChromeLayout
                        .transientSidebarKeepAliveDistance
                ).onChanged { _ in
                    navigation.handleRegularSidebarInteraction()
                }
            ),
            page: MobileCompactPageSurface(
                selectedTab: browser.shownTab,
                notices: pages.notices,
                showsNotices: !model.showsSettings,
                reduceMotion: reduceMotion,
                risesOverSetup: presentsPageOverSetup,
                tabPromotionNamespace: tabPromotionNamespace,
                completePagePresentation:
                    navigation.completePagePresentation,
                toolbarColorScheme: pageToolbarColorScheme,
                closedDisplay: closedDisplayPlacement,
                hidesClock: closedDisplayHidesClock,
                topBarRoom: compactTopBarRoom,
                backdrop: MobileCompactPageBackdrop(
                    isStartPage: showsStartPage,
                    hasSelectedPage: model.selectedPage != nil,
                    pageThemeColor: model.selectedPage?.themeColor,
                    underPageBackgroundColor:
                        model.selectedPage?.underPageColor,
                    space: browser.shownSpace
                ),
                detail: MobileSideStage(
                    navigation: navigation,
                    pages: pages,
                    cameraIsOnLeft: model.windowGeometry.cameraIsOnLeft,
                    displayHeight: model.windowGeometry.height,
                    allowsColumn: allowsSideColumn,
                    showsStartPage: showsStartPage,
                    page: { compactDetail(commandContext, beside: $0) },
                    tabs: { sideTabs }
                )
            )
            // The page covers the window while it shows, so Settings,
            // History and download prompts present from it; the floating
            // sidebar lives on it too.
            .sheet(isPresented: settingsSheet(overPage: true)) { settingsSheetContent }
            .sheet(item: listSheet(overPage: true)) { listSheetContent($0) }
            .modifier(downloadRiskConfirmation(overPage: true))
        )
    }

    /// The page of a narrow window with its bar, which a phone on its side has
    /// in a column beside the page.
    private func compactDetail(
        _ commandContext: MobileBrowserCommandContext, beside side: MobileSideWindow?
    ) -> some View {
        let isEdgeToEdge = presentation.usesEdgeToEdgeWebViewport(
            sidebarPresentation: navigation.regularSidebarPresentation)
        return MobileBrowserDetailView(
            browser: browser,
            pages: pages,
            spaceAccess: spaceAccess,
            address: model.addressBinding,
            isAddressEditing: $isAddressEditing,
            addressFocusRequest: addressFocusRequest,
            isCommandPalettePresented:
                commandPaletteMode != nil,
            commands: commandContext.paletteRegistry(shortcuts: shownShortcuts),
            isCompact: true,
            windowSize: availableRootSize,
            obscuresSystemSafeAreas: isEdgeToEdge,
            showsCompactToolbar: showsCompactPageToolbar,
            compactToolbarIsHidden:
                navigation.compactToolbarIsHidden,
            compactBarIsAway: navigation.compactBarIsAway,
            handleWebContentInteraction: {
                model.putPageToolbarAway()
                navigation.handleRegularPageInteraction()
            },
            submitAddress: submitAddress,
            beginNewTab: beginNewTab,
            showTabViewer: side == nil ? showTabViewer : toggleSideTabs,
            hideCompactToolbar: { side?.putButtonsAway() ?? navigation.hideCompactToolbar() },
            showCompactToolbar:
                navigation.showCompactToolbar,
            showSwipedTab: showSwipedTab,
            compactTransitionEnded: finishCompactTransition,
            transientBrowsing: transientBrowsing,
            didPromoteTransientPage: model.activateSelectedTab,
            showHistory: presentHistoryFromCommand,
            showDownloads: { presentListSheet(.downloads) },
            paletteMode: $commandPaletteMode,
            openLocation: openLocation,
            togglePageToolbar: model.togglePageToolbar,
            togglePageToolbarDock: model.togglePageToolbarDock,
            putPageToolbarAway: model.putPageToolbarAway,
            reopenClosedTab: reopenClosedTab,
            showArchive: presentArchiveFromCommand,
            barWindow: MobileBarContext.Window(
                bar: model.bar,
                openLibrary: { presentation.presentList(.library, in: self) },
                togglePrivateBrowsing: togglePrivateBrowsing,
                selectSpace: {
                    _ = model.selectSpaceFromCommand($0, beforeSynchronization: prepareForSpaceSwitch)
                },
                addSpace: { model.addSpaceFromBar(beforeSynchronization: dismissAddressFocus) }
            ),
            barEdge: compactBarEdge,
            // A page in a frame starts under the window's buttons with it.
            windowButtonsEdge: isEdgeToEdge ? model.windowGeometry.windowButtonsEdge : nil,
            setScrollingHidBar: navigation.setScrollingHidBar,
            side: side
        )
    }

    /// The tabs that open beside the page of a phone on its side.
    private var sideTabs: some View {
        MobileSideTabsPanel(pages: pages, spaceAccess: spaceAccess) { chromeNamespace, tabsNamespace in
            MobileBrowserSidebarSurface(
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess,
                utilityPresentationStyle: .sheet,
                showsPageBackdrop: true,
                reservesBottomChromeInset: true,
                presentsSelectedSpacePage: true,
                sidebarToggleAction: .hide,
                usesNativeNavigationTransition: false,
                compactChromeNamespace: chromeNamespace,
                commandPaletteHandoff: .neither,
                tabPromotionNamespace: tabsNamespace,
                address: model.addressBinding,
                isAddressEditing: $isAddressEditing,
                activateAddress: openLocation,
                selectTab: selectTab,
                presentSettings: model.openSettings,
                submitAddress: submitAddress,
                openURL: openURL,
                openNewTab: beginNewTab,
                showsBottomSpaceSwitcher: true,
                compactPageIsFullyPresented: false,
                listIsOnScreen: true,
                togglePrivateBrowsing: togglePrivateBrowsing,
                closePrivateBrowsing: closePrivateBrowsing,
                toggleSidebar: closeSideTabs,
                showsSidebarToggle: false,
                sidebarIsPresented: true,
                sidebarIsDocked: true,
                utilityPresentation: navigation.utilityPresentation,
                outsideLinkCount: navigation.outsideLinkCount
            )
        }
    }
}

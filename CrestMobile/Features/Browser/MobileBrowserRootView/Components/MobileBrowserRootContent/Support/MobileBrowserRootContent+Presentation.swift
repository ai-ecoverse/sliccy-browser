import SwiftUI
import UIKit

extension MobileBrowserRootContent {
    var browser: BrowserStore { model.browser }
    var pages: MobileBrowserPageStore { model.pages }
    var navigation: MobileBrowserNavigationState { model.navigation }
    var spaceAccess: BrowserSpaceAccessController { model.spaceAccess }
    var address: String { model.address }

    var presentation: MobileBrowserPresentation {
        MobileBrowserPresentation.fitting(settledRootSize, isPhone: Self.isPhone)
    }

    var presentsSplitView: Bool {
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space) else { return false }
        return model.presentedSplitMembers.count > 1
    }

    /// Whether the window shows the Start Page, or no tab at all.
    var showsStartPage: Bool {
        browser.shownTab.map { $0.surface == .startPage } ?? true
    }

    var usesBorderlessPageFrame: Bool {
        presentation.usesBorderlessPageFrame(
            // Only whether the page has a frame, so a drag of the border
            // width leaves the root alone.
            preferenceIsEnabled: BrowserDeviceAppearanceStore.shared.isBorderless,
            sidebarPresentation: navigation.regularSidebarPresentation
        )
    }

    var showsCompactPageToolbar: Bool {
        Self.showsCompactPageToolbar(
            sidebarPresentation: navigation.regularSidebarPresentation,
            presentsSplitView: presentsSplitView
        )
    }

    /// The compact toolbar shows under a docked sidebar's page, and under a
    /// presented split whatever the sidebar's placement.
    nonisolated static func showsCompactPageToolbar(
        sidebarPresentation: BrowserSidebarPresentation,
        presentsSplitView: Bool
    ) -> Bool {
        presentsSplitView || sidebarPresentation == .docked
    }

    /// The edge of its page a narrow window's bar stands at. A Start Page
    /// keeps only its way back to the tabs, always at the bottom, except while
    /// the bar is edited over it.
    var compactBarEdge: BarEdge {
        guard !showsStartPage || model.bar.editing.isActive else { return .bottom }
        return model.bar.layout?.edge ?? .bottom
    }

    /// The room a bar at the page's top takes from what else shows there.
    var compactTopBarRoom: CGFloat {
        guard showsCompactPageToolbar, compactBarEdge == .top, !barStandsBesidePage else { return 0 }
        let extraPadding = isOnClosedDisplay ? closedDisplayPlacement?.topBarExtraPadding ?? 0 : 0
        return MobileBrowserPageViewport.compactToolbarHeight + extraPadding
    }

    /// Whether the bar may leave the page's edge for a column beside the page.
    /// It is arranged at the edge, so its editor keeps it there.
    var allowsSideColumn: Bool { navigation.regularSidebarIsDocked && !model.bar.editing.isActive }

    /// Whether a page on show has its bar in that column, on a phone on its
    /// side.
    var barStandsBesidePage: Bool {
        guard allowsSideColumn else { return false }
        let form = MobileSideForm.fitting(
            isPhone: Self.isPhone, windowSize: availableRootSize, safeArea: EdgeInsets(),
            displayHeight: model.windowGeometry.height,
            placement: controlPlacement, cameraIsOnLeft: model.windowGeometry.cameraIsOnLeft)
        return form != nil
    }

    /// The scheme a compact page's side toolbar draws in: the Space's where it
    /// stands over the Space's colors, or nil over a web page.
    var pageToolbarColorScheme: ColorScheme? {
        guard showsStartPage || model.selectedPage == nil || toolbarStandsOnSpace else { return nil }
        return browser.shownSpace?.settings.paint.colorScheme(over: colorScheme)
    }

    /// Whether the closed iPhone Duo's toolbar stands beside the page, on the
    /// Space's theme.
    private var toolbarStandsOnSpace: Bool {
        isOnClosedDisplay && (closedDisplayPlacement ?? .sideToolbar).pageStandsBesideToolbar
    }

    /// How the closed iPhone Duo lays out a page that fills it, or nil while
    /// Full Screen is off. The bar's editor keeps the toolbar docked for as long
    /// as it is open, which nothing saves.
    var closedDisplayPlacement: MobileBrowserControlPlacement? {
        let appearance = BrowserDeviceAppearanceStore.shared
        guard appearance.fillsClosedDisplay else { return nil }
        return .closedDisplay(
            isDocked: appearance.docksClosedToolbar || model.bar.editing.isActive,
            toolbarIsOut: navigation.pageToolbarIsOut)
    }

    /// Whether that page hides the clock: while its tools are away and neither
    /// Settings nor a list covers it, unless the person keeps the clock.
    var closedDisplayHidesClock: Bool {
        closedDisplayPlacement?.showsPageTools == false
            && !BrowserDeviceAppearanceStore.shared.showsClockOnClosedDisplay
            && !model.showsSettings && presentedListSheet == nil
    }

    /// Brings back a sidebar hidden over a compact page, or nil where it leaves
    /// no button: over a split, whose bar has the way back, and where the page
    /// has controls of its own in the button's place.
    var restoreCompactSidebar: (() -> Void)? {
        guard !presentsSplitView, !pageHoldsBottomEdge else { return nil }
        return showRegularSidebar
    }

    /// Brings back a sidebar hidden beside a regular page, or nil while the
    /// element picker has the button's place.
    var restoreRegularSidebar: (() -> Void)? {
        guard !picksPageElement else { return nil }
        return toggleRegularSidebar
    }

    /// Whether a compact page has controls of its own along its bottom edge.
    private var pageHoldsBottomEdge: Bool {
        picksPageElement || model.selectedPage?.isFindPresented == true
            || transientBrowsing.coversShownPage(in: browser)
    }

    /// Whether the shown page's element picker, which stands along its bottom
    /// edge in every window, is up.
    private var picksPageElement: Bool { model.selectedPage?.elementPicker.isActive == true }

    /// Whether the window leaves the keyboard's room unused.
    var ignoresKeyboardSafeArea: Bool {
        !keyboard.takesRoom(inWindowOf: availableRootSize)
    }

    /// Whether this is a phone, which keeps the phone's layout on its side.
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    var compactPagePresentation: Binding<Bool> {
        Binding(
            get: {
                navigation.compactShowsPage
                    && !suspendsCompactPagePresentation
            },
            set: { isPresented in
                guard !suspendsCompactPagePresentation else { return }
                if isPresented {
                    navigation.selectTab()
                } else {
                    navigation.showTabViewer()
                }
            }
        )
    }

    /// Whether the page covers a narrow window, so a sheet shows from the
    /// page rather than from the window: a sheet asked of the window while
    /// the page covers it never appears.
    var pageCoversWindow: Bool {
        presentation.presentsPageOverTabViewer && compactPagePresentation.wrappedValue
    }

    /// Whether Settings shows as a sheet from the page, or from the window.
    func settingsSheet(overPage: Bool) -> Binding<Bool> {
        Binding(
            get: { model.showsSettings && pageCoversWindow == overPage },
            set: { model.showsSettings = $0 }
        )
    }

    /// Settings in its sheet, which shows the window's notices while it
    /// covers the window, so what Settings reports is never hidden under it.
    var settingsSheetContent: some View {
        MobileBrowserSettingsView(
            browser: browser, pages: pages, spaceAccess: spaceAccess, dataDeleter: dataDeleter,
            state: model.settings.state
        )
        .presentationSizing(.page)
        // A website Settings opens replaces the sheet with its new tab.
        .environment(
            \.browserOpenWebsite,
            BrowserOpenWebsiteAction { [model] url in
                model.settings.dismissSheet()
                model.openURL(url)
            }
        )
        .overlay(alignment: .top) {
            BrowserNoticeLayer(
                notices: pages.notices,
                alignment: .top,
                topInset: MobileBrowserRootLayout.compactOverlayTopPadding,
                sideInset: MobileBrowserRootLayout.displayEdgeMargin
            )
        }
    }

    /// The Space list showing as a sheet from the page, or from the window.
    func listSheet(overPage: Bool) -> Binding<MobileBrowserSidebarSpaceSheet?> {
        Binding(
            get: { pageCoversWindow == overPage ? presentedListSheet : nil },
            set: { presentedListSheet = $0 }
        )
    }

    func listSheetContent(_ request: MobileBrowserSidebarSpaceSheet) -> some View {
        MobileLibrarySheet(
            request: request, browser: browser, pages: pages, spaceAccess: spaceAccess, selectTab: selectTab,
            openURL: openURL, openSettings: model.openSettings)
    }

    /// Puts the shown Space's `surface` up as a sheet, unless the Space is
    /// locked.
    func presentListSheet(_ surface: BrowserUtilitySurface) {
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space) else { return }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        presentedListSheet = MobileBrowserSidebarSpaceSheet(surface: surface, assignment: assignment)
        if surface == .downloads {
            _ = pages.downloadCenter.acknowledgeItems(for: assignment.profileID)
        }
    }

    /// Asks about a risky download from the page, or from the window.
    func downloadRiskConfirmation(overPage: Bool) -> MobileDownloadRiskConfirmationModifier {
        MobileDownloadRiskConfirmationModifier(
            confirmation: pages.downloadRiskConfirmation,
            profileIDs: Set(browser.spaceModels.map(\.profileID)),
            asks: pageCoversWindow == overPage
        )
    }

    var compactTransition: MobileCompactChromeTransition {
        navigation.compactShowsPage ? .revealTabViewer(from: compactBarEdge) : .revealPage
    }

    var mobileBrowserCommandContext: MobileBrowserCommandContext {
        model.commandContext(
            transientBrowsing: transientBrowsing,
            layoutDirection: layoutDirection,
            usesPageToolbars: !presentation.usesEdgeToEdgeWebViewport(
                sidebarPresentation: navigation.regularSidebarPresentation
            ),
            togglePrivateBrowsing: togglePrivateBrowsing,
            openInPrivateBrowsing: { url in openInPrivateBrowsing?(url) },
            openNewTab: beginNewTab,
            openLocation: openLocation,
            prepareForSelectionSynchronization: dismissAddressFocus,
            prepareForSpaceSwitch: prepareForSpaceSwitch,
            toggleSidebar: toggleSidebarFromCommand,
            presentHistory: presentHistoryFromCommand,
            presentArchive: presentArchiveFromCommand,
            presentDownloads: presentDownloadsFromCommand
        )
    }
}

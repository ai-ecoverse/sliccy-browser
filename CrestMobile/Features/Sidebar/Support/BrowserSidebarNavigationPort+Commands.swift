import Foundation

extension BrowserSidebarNavigationPort {
    /// Binds the sidebar's navigation strip to the page a window's `commands`
    /// act on, so its buttons say what they would do: the Peek open over the
    /// shown tab, or else the tab's own page.
    ///
    /// The page is optional because the compact shell has none at all between
    /// tabs. Absent, every question answers the way an empty strip needs it to.
    init(commands: MobileCommandActions?, browser: BrowserStore, showHistory: @escaping () -> Void) {
        let page: () -> MobileBrowserPage? = { commands?.content?.commandPage }
        self.init(
            canGoBack: { page()?.live.canGoBack == true },
            canGoForward: { page()?.live.canGoForward == true },
            historyMenu: { browser.historyMenu($0, of: page(), in: browser.windowID) },
            perform: { commands?.perform($0) },
            goToHistoryEntry: { entry in
                guard page()?.corePage.id == entry.pageID else { return }
                browser.goToHistoryEntry(entry, in: browser.windowID)
            },
            showHistory: showHistory,
            isLoading: { page()?.live.isLoading == true },
            // A Start Page is a page of its own with nothing to load again.
            hasActivePage: { page().map { $0.live.displayURL != nil || $0.live.isLoading } == true },
            activeURL: { page()?.live.displayURL },
            clearCookiesAndReload: { commands?.perform(.clearSiteCookies) }
        )
    }
}

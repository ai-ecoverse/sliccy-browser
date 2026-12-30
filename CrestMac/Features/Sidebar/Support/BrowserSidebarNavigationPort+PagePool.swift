import Foundation

extension BrowserSidebarNavigationPort {
    /// Binds the sidebar's navigation strip to the window's card pool.
    ///
    /// The pool and the store are captured rather than read once: every closure
    /// goes back to them at call time, which is what keeps the strip's disabled
    /// states and its reload glyph inside Observation's tracking. The store
    /// asks the core for the history menus.
    init(
        pages: BrowserPagePool, commands: BrowserCommandActions?, browser: BrowserStore,
        showHistory: @escaping () -> Void
    ) {
        self.init(
            canGoBack: { pages.canGoBack },
            canGoForward: { pages.canGoForward },
            historyMenu: { browser.historyMenu($0, of: pages.activePage, in: browser.windowID) },
            perform: { commands?.perform($0) },
            goToHistoryEntry: { browser.goToHistoryEntry($0, in: browser.windowID) },
            showHistory: showHistory,
            isLoading: { pages.activePage?.live.isLoading == true },
            hasActivePage: { pages.activePage != nil },
            activeURL: { pages.activePage?.live.displayURL },
            clearCookiesAndReload: { await pages.activePage?.clearSiteData(.siteData) }
        )
    }
}

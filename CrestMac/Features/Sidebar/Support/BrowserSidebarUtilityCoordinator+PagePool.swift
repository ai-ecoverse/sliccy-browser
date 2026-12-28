import Foundation

extension BrowserSidebarUtilityCoordinator {
    /// Binds the sidebar's utility surfaces to the window's card pool.
    ///
    /// The windowed shell answers every utility action in place: history opens
    /// a tab in the Space the reader is looking at, a restored tab takes the
    /// selection, and a finished file goes to Finder. The pool is captured
    /// rather than read once, so each closure works against the session as it
    /// stands when the reader taps.
    init(
        browser: BrowserStore,
        pages: BrowserPagePool,
        spaceAccess: BrowserSpaceAccessController,
        showsUtilityPane: @escaping @MainActor () -> Bool = { true }
    ) {
        self.init(
            browser: browser,
            downloadCenter: pages.downloadCenter,
            spaceAccess: spaceAccess,
            platformActions: BrowserSidebarUtilityPlatformActions(
                openHistoryEntry: { url, assignment in
                    guard browser.openLink(url, matching: assignment) != nil
                    else { return }
                    pages.select()
                    pages.load(url)
                },
                selectRestoredTab: { tabID in
                    browser.selectTab(tabID)
                    pages.select()
                },
                openFinishedDownload: { item, destination in
                    guard item.phase.isComplete,
                        let destinationURL = item.destinationURL
                    else { return }
                    destination.send(destinationURL, to: BrowserWorkspaceFileOpener())
                }
            ),
            showsUtilityPane: showsUtilityPane
        )
    }
}

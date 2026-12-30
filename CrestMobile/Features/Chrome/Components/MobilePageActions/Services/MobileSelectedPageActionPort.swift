import UIKit

@MainActor
struct MobileSelectedPageActionPort {
    private let browser: BrowserStore
    private let pages: MobileBrowserPageStore
    private let spaceAccess: BrowserSpaceAccessController
    private let expectedAssignment: BrowserTabRuntimeAssignment

    init?(
        browser: BrowserStore,
        pages: MobileBrowserPageStore,
        spaceAccess: BrowserSpaceAccessController
    ) {
        guard let assignment = browser.shownTabAssignment else { return nil }
        self.init(browser: browser, pages: pages, spaceAccess: spaceAccess, expectedAssignment: assignment)
    }

    init(
        browser: BrowserStore,
        pages: MobileBrowserPageStore,
        spaceAccess: BrowserSpaceAccessController,
        expectedAssignment: BrowserTabRuntimeAssignment
    ) {
        self.browser = browser
        self.pages = pages
        self.spaceAccess = spaceAccess
        self.expectedAssignment = expectedAssignment
    }

    var isAvailable: Bool {
        activePage != nil
    }

    var pageAssignment: BrowserTabRuntimeAssignment? {
        isAvailable ? expectedAssignment : nil
    }

    var activePage: MobileBrowserPage? {
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space),
            browser.shownTabAssignment == expectedAssignment,
            let page = pages.activePage,
            page.tabID == expectedAssignment.tabID,
            page.spaceID == expectedAssignment.spaceID,
            page.profileID == expectedAssignment.profileID
        else { return nil }
        return page
    }

    var blockedPopupNotice: BrowserBlockedPopupNotice? {
        activePage?.blockedPopupNotice
    }

    var canAddToHomeScreen: Bool {
        !browser.isPrivateBrowsing && activePage?.canAddToHomeScreen == true
    }

    func togglePreferredContentMode() {
        activePage?.togglePreferredContentMode()
    }

    func addToHomeScreen(from source: CGRect?) {
        guard canAddToHomeScreen else { return }
        activePage?.addToHomeScreen(from: source)
    }
}

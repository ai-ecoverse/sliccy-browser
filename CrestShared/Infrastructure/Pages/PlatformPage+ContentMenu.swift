import Foundation

/// The rows of Crest's in a page's context menu, which the core answers and
/// runs. The page's engine keeps its own rows around them.
extension BrowserPlatformPage {
    // MARK: - Actions - Menus

    /// Crest's rows for `link` and `selection`, as the window that shows the
    /// page offers them now, or nil while none does. An element picker reaches
    /// every frame here, so the core needn't know which one was clicked.
    func contentMenu(link: URL?, selection: String? = nil) -> PageContentMenuAnswer? {
        guard let browser = host?.browser else { return nil }
        return try? browser.core.query(
            PageContentMenu(
                windowID: browser.windowID, pageID: corePage.id, linkURL: link?.absoluteString,
                selectionText: selection, isMainFrame: true, canCheckSpelling: false))
    }

    /// Runs the row `choice` in the window that shows the page. The core does
    /// nothing for a row the page no longer offers.
    func choose(_ choice: MenuChoice) {
        let page = BrowserSpaceRuntimeAssignment(spaceID: spaceID, profileID: profileID)
        host?.browser.choose(choice, matching: linkNavigationContext?.assignment ?? page)
    }
}

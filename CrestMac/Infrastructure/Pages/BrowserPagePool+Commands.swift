import AppKit

/// What the window's commands ask of its pages, beside the pages' own actions.
extension BrowserPagePool {
    // MARK: - Variables

    /// The tabs selected in the sidebar, while the selection has this window's
    /// keyboard and Close Tab closes them. A Quick Window in front, a page or a
    /// field with the keyboard, and a selection of the shown tab alone leave
    /// the close to the shown tab.
    var closingSidebarSelection: BrowserCapturedSelection? {
        let selection = browser.tabMultiSelection
        guard let window = presentationWindow, window.isKeyWindow, selection.hasKeyboard(in: window),
            let item = selection.focusedItem, let request = BrowserSidebarSelection.capture(for: item, in: browser),
            request.rootItems != browser.shownTab.map({ [BrowserSelectionItemID.tab($0.id)] })
        else { return nil }
        return request
    }

    // MARK: - Actions - Opening

    /// Opens the documents Crest shows among `urls` as tabs in the Space
    /// `assignment` names, and shows the last; false when none opened.
    @discardableResult
    func openLocalDocuments(_ urls: [URL], in assignment: BrowserSpaceRuntimeAssignment) -> Bool {
        var selected: URL?
        for url in urls where ExternalLocalDocument.accepts(url) {
            guard browser.openNewTab(url: url, matching: assignment) != nil else { continue }
            selected = url
        }
        guard let selected else { return false }
        select()
        load(selected)
        return true
    }
}

extension MobileBrowserRootModel {
    /// Opens the editor of the layout the window draws now. A narrow window's
    /// arranges the bar over a page, so Settings leaves and the page, or an
    /// empty Start Page, comes up; a wide window's Settings stays in its tab.
    /// Find in Page and picking an element stand where the bar does, so both
    /// end. Neither editor opens over a locked Space.
    func customizeLayout() {
        guard !selectedSpaceIsLocked else { return }
        guard navigation.presentation.presentsPageOverTabViewer else { return windowLayout.editing.begin() }
        settings.dismissSheet()
        if !navigation.compactShowsPage { activateSelectedTab() }
        // With no page up there is no bar, and nothing to close the editor.
        guard navigation.compactShowsPage else { return }
        navigation.showCompactToolbar()
        if let page = selectedPage {
            if page.isFindPresented { page.dismissFind() }
            if page.elementPicker.isActive { page.elementPicker.cancel() }
        }
        bar.editing.begin()
    }
}

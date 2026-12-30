/// The engine took the page to a full-screen window of its own, or brought it
/// back.
struct BrowserPageFullscreenWindowChanged: BrowserPageEngineEvent {
    // MARK: - Variables

    let isActive: Bool

    // MARK: - Actions - Page

    func apply(to page: BrowserPage) {
        page.isInFullscreenWindow = isActive
    }
}

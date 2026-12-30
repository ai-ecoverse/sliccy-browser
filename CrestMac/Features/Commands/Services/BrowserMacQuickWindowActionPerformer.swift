import AppKit

/// Does in a Quick Window what the core asks of it. It shows one page and has
/// no tabs, so the core knows it by its page alone.
@MainActor
final class BrowserMacQuickWindowActionPerformer: BrowserMacActionPerformer {
    // MARK: - Variables

    private let model: BrowserQuickWindowModel
    private let id: UUID

    override var shownPage: BrowserPage? { model.page }
    override var nativeWindow: NSWindow? { windows?.quickWindow(id) }
    /// A new window is no copy of the one the page goes back to.
    override var sourceWindowID: UUID? { nil }

    // MARK: - Initializers

    init(
        id: UUID, model: BrowserQuickWindowModel, pages: BrowserPagePool, chrome: BrowserChromeState,
        windows: BrowserMacWindows, spaceAccess: BrowserSpaceAccessController
    ) {
        self.id = id
        self.model = model
        super.init(
            browser: model.browser, pages: pages, chrome: chrome, windows: windows, spaceAccess: spaceAccess)
    }

    // MARK: - Actions - Lookup

    override func page(_ id: UUID) -> BrowserPage? {
        model.page.flatMap { $0.corePage.id == id ? $0 : nil }
    }

    // MARK: - Actions - Windows

    /// An empty Quick Window opens in this one's Space and hands its page to
    /// the same browser window, with a page here or without.
    override func openQuickWindow(_ value: OpenQuickWindow) {
        let request = model.presentedRequest
        windows?.openQuickWindow(.empty(spaceAssignment: request.assignment, targetWindowID: request.targetWindowID))
    }

    /// Opens the palette from the window's address field, which has an address
    /// even before its page loads.
    override func openLocationPalette(_ value: OpenLocationPalette) {
        chrome.toggleLocation(model.address)
    }

    // MARK: - Actions - Tabs of Crest's own

    /// Settings and Getting Started are tabs, which open in the browser window
    /// the person used, brought forward, or else in a new one.
    override func openSettings(_ value: OpenSettings) {
        windows?.performerBringingBrowserWindowForward()?.openSettings(value)
    }

    override func openGettingStarted(_ value: OpenGettingStarted) {
        windows?.performerBringingBrowserWindowForward()?.openGettingStarted(value)
    }

    // MARK: - Actions - Site Controls

    override func openNextExtension(_ value: OpenNextExtension) {
        let space = model.spaceModel.flatMap { spaceAccess.isLocked($0) ? nil : $0 }
        openNextExtension(in: space, page: model.page)
    }
}

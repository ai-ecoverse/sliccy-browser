import AppKit
import Observation

@Observable
@MainActor
final class BrowserMacWindowModel {
    let request: BrowserMacWindowRequest
    let browser: BrowserStore
    let pages: BrowserPagePool
    let chrome: BrowserChromeState
    let transientBrowsing: BrowserTransientBrowsingCoordinator
    let spaceSettingsPresentation = BrowserSpaceSettingsPresentationState()
    let windowState: BrowserWindowStateStore
    /// Whether the window may close when the person asks: the core asks the
    /// pages that go with it, which a temporary window's are and a normal
    /// window's, which the other windows keep, are not. A window an extension
    /// asked for asks the pages its engine opened there, which close with the
    /// extension's window.
    let closeGate: BrowserWindowCloseGate
    /// Does what the core asks of the window, from the moment it opens.
    @ObservationIgnored private(set) var performer: BrowserMacActionPerformer?
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored var tearOffPlacement: BrowserMacTabTearOffPlacement?

    var id: UUID { request.id }
    var isTemporary: Bool { request.kind == .temporary }

    init(
        request: BrowserMacWindowRequest, browser: BrowserStore, pages: BrowserPagePool,
        transientBrowsing: BrowserTransientBrowsingCoordinator, windowState: BrowserWindowStateStore
    ) {
        self.request = request
        self.browser = browser
        self.pages = pages
        self.transientBrowsing = transientBrowsing
        self.windowState = windowState
        let extensionPages =
            request.extensionSpaceID == nil ? nil : ExtensionPages(core: browser.core, windowID: browser.windowID)
        closeGate = BrowserWindowCloseGate(core: browser.core) { [windowID = browser.windowID] in
            if let closing = extensionPages?.closingRequest() { return closing }
            return PrepareToCloseWindows(requestID: UUID(), windowIDs: [windowID])
        }
        chrome = BrowserChromeState(sidebarIsPresented: windowState.sidebarIsPresented ?? true)
    }
}

// MARK: - Actions

extension BrowserMacWindowModel {
    /// Has the window do what the core asks of it, opening others among
    /// `windows`.
    func takeRequests(in windows: BrowserMacWindows, spaceAccess: BrowserSpaceAccessController) {
        guard performer == nil else { return }
        let performer = BrowserMacActionPerformer(
            browser: browser, pages: pages, chrome: chrome, windows: windows, spaceAccess: spaceAccess)
        performer.follow()
        self.performer = performer
    }
}

// MARK: - Types

extension BrowserMacWindowModel {
    /// The pages an engine opened by itself in a window an extension asked
    /// for. The extension's window closes them with it, so closing the window
    /// asks them first, as closing their tabs would.
    @MainActor
    final class ExtensionPages {
        private weak var core: CrestCore?
        private let windowID: UUID
        private var pageIDs: [UUID] = []

        init(core: CrestCore, windowID: UUID) {
            self.core = core
            self.windowID = windowID
            core.follow(OfferedPageAdopted.self, owner: self) { [weak self] adopted in
                guard let self, adopted.windowID == self.windowID else { return }
                pageIDs.append(adopted.pageID)
            }
        }

        /// Asks the ones the window still hosts, or nil when it hosts none.
        func closingRequest() -> PrepareToClosePages? {
            guard let pages = core?.state.pages else { return nil }
            pageIDs.removeAll { pages[$0]?.windowID != windowID }
            return pageIDs.isEmpty ? nil : PrepareToClosePages(requestID: UUID(), pageIDs: pageIDs)
        }
    }
}

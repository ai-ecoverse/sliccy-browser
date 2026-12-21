import AppKit
import Observation
import SwiftUI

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
        // Page commands act on a Peek only once it opens, not while its link
        // is still being dragged.
        // A Peek opened over a pinned tab a group shares belongs to the Space
        // it opened in, so another Space showing that tab doesn't show it.
        pages.isPeekOpen = { [weak transientBrowsing, weak browser] request in
            guard let browser, request.isSelected(in: browser) else { return false }
            return transientBrowsing?.presentationPhase(for: request) == .committed
        }
        // Closes as the Peek's own Close button does: back into its link,
        // where the card removes itself once it lands, or with Reduce Motion
        // a fade.
        pages.dismissPeek = { [weak transientBrowsing] request in
            let reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            withAnimation(CrestMotion.peekDismissal.unlessReducingMotion(reducesMotion)) {
                if !reducesMotion, transientBrowsing?.closePeekIntoSource(request) == true { return }
                _ = transientBrowsing?.dismissPeek(request)
            }
        }
        pages.peekRequests = { [weak transientBrowsing] in transientBrowsing?.peekRequests ?? [] }
        pages.removePeek = { [weak transientBrowsing] in transientBrowsing?.dismissPeek($0) }
        let extensionPages =
            request.extensionSpaceID == nil ? nil : ExtensionPages(core: browser.core, windowID: browser.windowID)
        closeGate = BrowserWindowCloseGate(core: browser.core) { [windowID = browser.windowID] in
            if let closing = extensionPages?.closingRequest() { return closing }
            return PrepareToCloseWindows(requestID: UUID(), windowIDs: [windowID])
        }
        chrome = BrowserChromeState(sidebarIsPresented: windowState.sidebarIsPresented ?? true)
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
            core.followAdoptedPages(self) { [weak self] adopted in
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

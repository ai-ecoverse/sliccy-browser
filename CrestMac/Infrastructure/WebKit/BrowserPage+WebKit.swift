import Foundation
import WebKit

/// The page's WebKit-only state, read by its WebKit delegate conformances and
/// bridges. Each is empty when another engine hosts the page.
extension BrowserPage {
    var webKitAdapter: BrowserWebKitPageAdapter? { engineAdapter as? BrowserWebKitPageAdapter }
    /// The page WebKit's binding built for this page, or nil when another
    /// engine hosts it.
    var webKitEnginePage: WebKitEnginePage? { webKitAdapter?.webKitPage }
    var webKitView: WKWebView? { webKitAdapter?.webView }

    var activeNavigation: WKNavigation? {
        get { webKitAdapter?.activeNavigation }
        set { webKitAdapter?.activeNavigation = newValue }
    }

    /// Supplemental history for link entries WebKit leaves out of its lists.
    var navigationHistory: BrowserPageNavigationHistory {
        get { webKitAdapter?.webKit.history ?? BrowserPageNavigationHistory() }
        set { webKitAdapter?.webKit.history = newValue }
    }

    var geolocationCoordinator: BrowserGeolocationCoordinator? { webKitAdapter?.geolocationCoordinator }

    /// Tells WebKit what the page keeps doing out of sight once it shows
    /// `url`. WebKit reads this as the page joins the process that loads the
    /// address, so telling it once the document is there comes too late.
    func synchronizeBackgroundActivity(headingTo url: URL?) {
        guard let preferences = webKitView?.configuration.preferences else { return }
        BrowserWebKitFeatureFlagStore.active.applyBackgroundActivity(to: preferences, headingTo: url)
    }

    /// Whether the page may fetch from any site for an allowed origin: never
    /// in a private window, nor in a locked Space.
    var mayReachAnySite: Bool {
        !isPrivateBrowsing && host?.browser.showsUnlockedSpace(spaceID) == true
    }

    /// Applies a change to who may use the network bridge to the document on
    /// screen.
    func refreshNetworkBridge() {
        guard let webView = webKitView else { return }
        webKitAdapter?.networkBridge?.refresh(in: webView)
        webKitAdapter?.folderBridge?.refresh(in: webView)
    }

    func applyContentBlocking(
        policy: ContentBlockingPolicy,
        balancedRuleLists: [WKContentRuleList],
        activation: BrowserContentRuleListActivation = .onNextNavigation
    ) {
        webKitAdapter?.applyContentBlocking(
            policy: policy,
            balancedRuleLists: balancedRuleLists,
            reloadsImmediately: activation == .immediately && pageEngine.currentURL != nil
        )
    }

    func updateUnderPageBackground() {
        webKitView?.underPageBackgroundColor =
            completedNavigationCount == 0 ? .clear : nil
    }

    /// Tells the core the page's current navigation failed with `error`,
    /// which `replacedDocument` when it came after the new document took the
    /// page's place. A navigation that became a download or was cancelled is
    /// no failure, and only ends.
    func recordNavigationFailure(
        _ error: any Error,
        replacedDocument: Bool,
        navigation: WKNavigation?
    ) {
        guard isCurrentNavigation(navigation), let reporter = webKitAdapter?.reporter else { return }
        activeNavigation = nil
        // A load that ends here commits no entry to take the core's identity,
        // which a load asked for since then may still be waiting for.
        if webKitEnginePage?.engine.isSupersededStoppedNavigation(navigation) != true {
            navigationHistory.expectEntry(nil)
        }
        if let failure = PageFailure(
            error: error, replacedDocument: replacedDocument, fallbackURL: reporter.pendingURL ?? webKitView?.url)
        {
            reporter.failed(failure)
        } else {
            reporter.interrupted()
        }
    }

    /// Whether this page's own web view sent `scriptMessage`.
    ///
    /// A popup shares its opener's `WKUserContentController`, so the opener's
    /// user scripts run inside the popup's document and post to the opener's
    /// handlers. Without this check a popup's form would be read against the
    /// opener's top-level origin, and an accepted fill would be evaluated in the
    /// opener's web view against a frame belonging to the popup's.
    private func isOwnScriptMessage(_ scriptMessage: WKScriptMessage) -> Bool {
        scriptMessage.webView === webKitView
    }

    /// Reads what the credential bridge posted from this page's web view. A
    /// popup shares this page's controller, so its bridge posts here too: a
    /// message another page's web view sent goes to that page, whose own
    /// credential session reads it and fills its own frames.
    func receiveCredentialMessage(_ scriptMessage: WKScriptMessage) {
        guard let webView = webKitView else { return }
        if let source = scriptMessage.webView, source !== webView {
            webKitEnginePage?.binding?.page(showing: source)?.host?.receiveCredentialMessage(scriptMessage)
            return
        }
        credentialSession.receive(scriptMessage, in: webView)
    }

    /// Answers the cosmetic bridge of this page's web view, or hands a
    /// popup's message, which arrives through its opener's controller, to the
    /// popup's own page.
    func receiveCosmeticFilterMessage(_ scriptMessage: WKScriptMessage) {
        guard let webView = webKitView else { return }
        if let source = scriptMessage.webView, source !== webView {
            webKitEnginePage?.binding?.page(showing: source)?.host?
                .receiveCosmeticFilterMessage(scriptMessage)
            return
        }
        let session =
            cosmeticFilters
            ?? BrowserCosmeticFilterSession(
                webView: webView, core: downloadCenter.core, spaceID: spaceID, picker: elementPicker)
        cosmeticFilters = session
        session.receive(scriptMessage)
    }

    /// Records the link the person just right-clicked, moments before WebKit
    /// hands AppKit the menu that right-click opens.
    func receiveLinkContextMessage(_ scriptMessage: WKScriptMessage) {
        guard isOwnScriptMessage(scriptMessage),
            scriptMessage.name
                == BrowserLinkContextContentBridge.messageHandlerName
        else { return }
        if scriptMessage.frameInfo.isMainFrame,
            let activation = BrowserDownloadSourceCapture(
                messageBody: scriptMessage.body
            )
        {
            downloadSourceStore.record(activation)
            return
        }
        linkContextCapture.record(body: scriptMessage.body)
    }
}

// MARK: - WebKit hosting

extension BrowserPage: WebKitPageHosting {
    /// The page shows itself heading to `url`, which only an app-initiated
    /// load may reach when it is a local file.
    func prepareToLoad(_ url: URL) {
        appInitiatedURL = url
        prepareForNavigation(to: url)
    }

    func navigationRequested(to url: URL?) {
        navigationReporter?.requested(url)
    }

    func mediaActivityMayHaveChanged() {
        refreshMediaActivity()
    }

    func historyMayHaveChanged() {
        navigationReporter?.reportHistoryAgain()
    }
}

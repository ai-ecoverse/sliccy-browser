import Foundation
import WebKit

/// The page's navigation gates that read WebKit's own navigation objects.
extension BrowserPlatformPage {
    /// The WebKit port behind this page, or nil when another engine hosts it.
    var webKitEngine: BrowserWebKitPageEngine? { (pageEngine as any BrowserPageEngine) as? BrowserWebKitPageEngine }
    /// Whether WebKit's warning stands where the page would be.
    var showsFraudWarning: Bool { webKitEngine?.fraudWarning.isShown == true }
    /// Whether the person has yet to answer a question that WebKit's
    /// navigation waits for: to send a form again, or to leave the page.
    var isAskingToNavigate: Bool {
        webKitEnginePage?.formResubmission.isAsking == true || webKitEngine?.isAskingToLeave == true
    }

    /// Tells the core WebKit ended the page's web content process. The core
    /// decides whether WebKit reloads it now, once a window shows it, or
    /// whether the page shows the failure.
    func reportWebContentProcessStopped() {
        corePage.report(
            PageCrashed(
                pageID: corePage.id, domain: WKError.errorDomain,
                code: Int64(WKError.Code.webContentProcessTerminated.rawValue)))
    }

    /// True when Crest, not web content, asked for this navigation. Two signals
    /// answer that: the exact URL Crest last passed to `load(_:)`, which web
    /// content never reaches, and a source frame that is not a web document —
    /// WebKit reports an empty origin for a load the app started against a web
    /// view with no page yet, and a `file:` origin for a local document's own
    /// links. Only such a navigation may reach a `file:` URL.
    func isAppInitiated(_ navigationAction: WKNavigationAction) -> Bool {
        if let appInitiatedURL, navigationAction.request.url == appInitiatedURL {
            return true
        }
        if let sourceOriginProvider = navigationAction as? any BrowserNavigationActionSourceOriginProviding {
            guard let origin = sourceOriginProvider.browserSourceOrigin else {
                return false
            }
            if origin.scheme.isEmpty, origin.host.isEmpty {
                return true
            }
            return UrlScheme.named(origin.scheme) == .file
        }
        let origin = navigationAction.sourceFrame.securityOrigin
        let scheme = origin.protocol.lowercased()
        if scheme.isEmpty, origin.host.isEmpty {
            return true
        }
        return UrlScheme.named(scheme) == .file
    }

    /// Lets the core judge the link `navigationAction` follows, once WebKit may
    /// load it, and answers WebKit. Each platform says where the person
    /// activated the link and opens a modified click's tab.
    func decideLinkPolicy(
        for navigationAction: WKNavigationAction,
        in webView: WKWebView,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let sourcePresentation = linkSourcePresentation(for: navigationAction, in: webView)
        // The core decides what the link does, as it does for Chromium's.
        let webKitPage = webKitEnginePage
        let decision =
            webKitPage?.linkActivation(to: navigationAction.request.url, gesture: navigationAction.linkGesture)
            ?? .navigate
        // A Peek keeps its link's referrer through a staged request, as it
        // does on Chromium.
        let engineNavigation = decision.stagesLink ? webKitPage?.stageLink(navigationAction.request) : nil
        if let request = decision.peekRequest(
            destinationURL: navigationAction.request.url,
            context: linkNavigationContext, sourcePresentation: sourcePresentation,
            engineNavigation: engineNavigation)
        {
            openPeek(request)
            decisionHandler(.cancel)
            return
        }
        if let engineNavigation { corePage.discardStagedLink(engineNavigation) }
        if decision.opensTab {
            routeModifiedLink(navigationAction.request, selecting: decision.selectsTab)
            decisionHandler(.cancel)
            return
        }
        guard navigationAction.targetFrame?.isMainFrame == true else { return decisionHandler(.allow) }
        let destination = navigationAction.request.url
        // Another navigation replaced the one that asked.
        webKitPage?.formResubmission.withdraw()
        if navigationAction.navigationType == .formResubmitted {
            guard let webKitPage else { return decisionHandler(.cancel) }
            guard committedNavigationCount > 0 else {
                // A tab brought back shows nothing to stay on, so it opens the
                // address without the form rather than ask as Crest starts.
                decisionHandler(.cancel)
                if let destination { corePage.load(destination) }
                return
            }
            webKitPage.askToSendFormAgain(to: destination) { [weak self] answer in
                switch answer {
                case .send:
                    guard let self else { return decisionHandler(.cancel) }
                    self.leave(for: navigationAction, in: webView, decisionHandler: decisionHandler)
                case .stay:
                    decisionHandler(.cancel)
                    self?.navigationReporter?.stayed()
                case .withdrawn:
                    decisionHandler(.cancel)
                }
            }
            return
        }
        leave(for: navigationAction, in: webView, decisionHandler: decisionHandler)
    }

    /// Lets the page go where `navigationAction` leads, once its document
    /// agrees to be left.
    private func leave(
        for navigationAction: WKNavigationAction,
        in webView: WKWebView,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let destination = navigationAction.request.url
        let followsLink = navigationAction.navigationType == .linkActivated
        let proceed: @MainActor (BrowserPlatformPage) -> Void = { page in
            if followsLink { page.navigationHistory.recordLink(to: destination, in: webView.backForwardList) }
            page.prepareForNavigation(to: destination)
            decisionHandler(.allow)
        }
        guard let engine = webKitEngine else { return proceed(self) }
        engine.departure.ask(to: destination, through: engine) { [weak self] answer in
            switch answer {
            case .leave:
                guard let self else { return decisionHandler(.cancel) }
                proceed(self)
            case .stay:
                decisionHandler(.cancel)
                self?.navigationReporter?.stayed()
            case .withdrawn:
                decisionHandler(.cancel)
            }
        }
    }

    /// Whether `navigationResponse` waits for the person to answer WebKit's
    /// warning about its page. It is then answered again, or refused.
    func waitsForFraudWarning(
        _ navigationResponse: WKNavigationResponse,
        in webView: WKWebView,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
    ) -> Bool {
        guard navigationResponse.isForMainFrame, let engine = webKitEngine else { return false }
        return engine.fraudWarning.holds(
            proceed: { [weak self] in
                guard let self else { return decisionHandler(.cancel) }
                self.webView(webView, decidePolicyFor: navigationResponse, decisionHandler: decisionHandler)
            },
            cancel: { decisionHandler(.cancel) })
    }

    /// Whether the warning refuses `navigationAction`, a step back WebKit
    /// takes from the wrong page.
    func isRefusedByFraudWarning(_ navigationAction: WKNavigationAction) -> Bool {
        guard navigationAction.targetFrame?.isMainFrame == true, let engine = webKitEngine else { return false }
        return !engine.fraudWarning.allows(navigationAction.navigationType, to: navigationAction.request.url)
    }

    /// Answers WebKit for a navigation's response: a media file the page opened
    /// directly plays in a document of its own, and anything else loads when
    /// WebKit can show it.
    func decideResponsePolicy(
        for navigationResponse: WKNavigationResponse,
        in webView: WKWebView,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
    ) {
        if let mediaNavigation = BrowserDirectMediaNavigation.classify(
            canShowMIMEType: navigationResponse.canShowMIMEType,
            isForMainFrame: navigationResponse.isForMainFrame,
            response: navigationResponse.response
        ) {
            decisionHandler(.cancel)
            Task { @MainActor [weak webView] in
                webView?.loadSimulatedRequest(
                    mediaNavigation.request,
                    responseHTML: mediaNavigation.responseHTML
                )
            }
            return
        }
        let policy = BrowserNavigationDecider.decidePolicy(
            canShowMIMEType: navigationResponse.canShowMIMEType,
            response: navigationResponse.response
        )
        if policy == .download { expectDownload(of: navigationResponse) }
        decisionHandler(policy)
    }

    /// Remembers that Crest answers `navigationResponse` with a download, so
    /// one WebKit loses is noticed. WebKit says how a navigation ended for the
    /// main frame only, so an embedded frame's response can't be followed.
    func expectDownload(of navigationResponse: WKNavigationResponse) {
        guard navigationResponse.isForMainFrame else { return }
        webKitEnginePage?.expectDownload(of: navigationResponse, navigation: activeNavigation)
    }

    /// Tells WebKit's downloads that `navigation` failed with `error` before
    /// it showed a document, which is how one that became a download ends.
    /// Runs before the page records the failure, which ends the navigation.
    func reportDownloadNavigationEnded(_ navigation: WKNavigation?, error: any Error) {
        webKitEnginePage?.downloadNavigationEnded(
            navigation ?? activeNavigation, interrupted: PageFailure.isPolicyInterruption(error))
    }

    /// Lets the page's host retire the page when its first navigation became
    /// a download, leaving it with nothing to show.
    func discardDownloadOnlySurfaceIfNeeded() {
        guard committedNavigationCount == 0 else { return }
        Task { @MainActor [weak self] in
            guard let self, committedNavigationCount == 0 else { return }
            host?.discardDownloadOnlyPage(self)
        }
    }

    func isCurrentNavigation(_ navigation: WKNavigation?) -> Bool {
        // WebKit can deliver a callback late, after its navigation finished or
        // was replaced. An identified navigation is only current while it is
        // still the active one, so a stale failure cannot paint an error over a
        // page that already loaded. Callbacks that identify no navigation stay
        // accepted because WebKit reports unattributed loads that way.
        guard let navigation else { return true }
        return activeNavigation === navigation
    }
}

import Foundation
import WebKit

/// An empty window a page opened that the core gave no place, as a Quick
/// Window's or a Peek's page gets none. Some sites open such a window first and
/// then point it at a file, so WebKit gets a web view nobody sees. A download
/// it starts runs as the opener's own, under the opener's site choices, and a
/// page it would show is the opener's to load instead. The window never shows
/// a document, plays sound, asks a question or opens a window, and it ends
/// with the first thing it loads or at its time limit.
@MainActor
final class WebKitDownloadWindow: NSObject {
    // MARK: - Static Variables

    /// How long a window may wait for its download, from when it opened.
    static let lifetime: Duration = .seconds(15)

    // MARK: - Variables

    /// The web view WebKit loads the window's address in.
    let webView: WKWebView
    private weak var opener: WebKitEnginePage?
    /// Hands the opener the request for a page the window would have shown.
    private let showsPage: @MainActor (URLRequest) -> Void
    /// Lets go of this window, which its opener's binding keeps.
    private let ended: @MainActor (WebKitDownloadWindow) -> Void
    private var deadline: Task<Void, Never>?
    /// The request the window is loading, unless it sends a form, which is
    /// never sent a second time.
    private var repeatableRequest: URLRequest?
    private var hasEnded = false

    // MARK: - Initializers

    /// The window `popup` asks for on behalf of `opener`, which lasts for
    /// `lifetime` at most and then calls `ended`. `showsPage` takes the
    /// request for a page the window would have shown, which the site then
    /// gets a second time.
    init(
        _ popup: WebKitPopup, from opener: WebKitEnginePage, lifetime: Duration = WebKitDownloadWindow.lifetime,
        showsPage: @escaping @MainActor (URLRequest) -> Void, ended: @escaping @MainActor (WebKitDownloadWindow) -> Void
    ) {
        webView = WKWebView(frame: .zero, configuration: popup.configuration)
        self.opener = opener
        self.showsPage = showsPage
        self.ended = ended
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.setAllMediaPlaybackSuspended(true)
        deadline = Task { [weak self] in
            try? await Task.sleep(for: lifetime)
            guard !Task.isCancelled else { return }
            self?.end()
        }
    }

    // MARK: - Actions

    /// Stops the window, once. WebKit may be calling this window now, so it
    /// goes after WebKit's call returns.
    func end() {
        guard !hasEnded else { return }
        hasEnded = true
        deadline?.cancel()
        ended(self)
        Task { webView.stopLoading() }
    }

    /// Runs `download`, which took the place of what the window was loading,
    /// as the opener's own.
    private func handOver(_ download: WKDownload) {
        if !hasEnded, let opener {
            opener.startDownload(download)
        } else {
            download.cancel { _ in }
        }
        end()
    }
}

// MARK: - WKNavigationDelegate

extension WebKitDownloadWindow: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        // A frame written into the empty document would be a page of its own.
        guard !hasEnded, navigationAction.targetFrame?.isMainFrame == true else { return decisionHandler(.cancel) }
        // `window.open()` without a destination has no address to judge.
        let url = navigationAction.request.url
        guard url?.scheme == nil || SchemeHandling.disposition(for: url).kind == .engine else {
            decisionHandler(.cancel)
            return end()
        }
        repeatableRequest = navigationAction.request.httpMethod == "GET" ? navigationAction.request : nil
        decisionHandler(navigationAction.shouldPerformDownload ? .download : .allow)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
    ) {
        guard !hasEnded else { return decisionHandler(.cancel) }
        let policy = BrowserNavigationDecider.decidePolicy(
            canShowMIMEType: navigationResponse.canShowMIMEType, response: navigationResponse.response)
        guard policy == .download else {
            decisionHandler(.cancel)
            end()
            if let repeatableRequest { showsPage(repeatableRequest) }
            return
        }
        decisionHandler(.download)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) {
        if webView.url?.scheme?.lowercased() != "about" { end() }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        handOver(download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        handOver(download)
    }

    func webView(
        _ webView: WKWebView,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler:
            @escaping @MainActor @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        // Nobody sees this window, so it asks for no password and accepts no
        // certificate the system does not trust.
        let isServerTrust = challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
        completionHandler(isServerTrust ? .performDefaultHandling : .rejectProtectionSpace, nil)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        end()
    }
}

// MARK: - WKUIDelegate

/// WebKit opens no window and answers a script's dialog as dismissed where a
/// delegate leaves them out. The questions it would ask by itself are refused.
extension WebKitDownloadWindow: WKUIDelegate {
    func webViewDidClose(_ webView: WKWebView) {
        end()
    }

    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.deny)
    }

    @available(macOS 27.0, iOS 27.0, *)
    func webView(
        _ webView: WKWebView,
        requestGeolocationPermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.deny)
    }
}

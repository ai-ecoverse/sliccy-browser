import WebKit

/// The user agent WebKit puts on this app's pages. WebKit says it only through
/// a page, so an empty one of its own answers, once, when a client first asks.
/// It loads a document first: before that, an iPad's page still names the iPad
/// where every later one names a Mac.
@MainActor
final class WebKitPageUserAgent: NSObject, WKNavigationDelegate {
    // MARK: - Static Variables

    /// How long a client waits for a page that never answers, as one whose
    /// process the system suspended.
    private static let limit: Duration = .seconds(5)

    // MARK: - Variables

    private var known: String?
    private var reading: Task<String?, Never>?
    private var webView: WKWebView?
    private var answering: CheckedContinuation<String?, Never>?

    // MARK: - Actions

    /// The user agent, or nothing when the page doesn't say it. The next
    /// client then asks again.
    func value() async -> String {
        if let known { return known }
        let reading = reading ?? Task { await read() }
        self.reading = reading
        known = await reading.value
        self.reading = nil
        return known ?? ""
    }

    private func read() async -> String? {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.applicationNameForUserAgent = BrowserPlatformUserAgent.applicationName
        configuration.defaultWebpagePreferences.preferredContentMode = BrowserPlatformWebKit.preferredContentMode
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        self.webView = webView
        let limit = Task {
            try? await Task.sleep(for: Self.limit)
            if !Task.isCancelled { answer(nil) }
        }
        defer { limit.cancel() }
        return await withCheckedContinuation { continuation in
            answering = continuation
            webView.loadHTMLString("", baseURL: nil)
        }
    }

    private func ask() {
        webView?.evaluateJavaScript("navigator.userAgent") { [weak self] result, _ in self?.answer(result as? String) }
    }

    private func answer(_ userAgent: String?) {
        answering?.resume(returning: userAgent)
        answering = nil
        webView = nil
    }

    // MARK: - Actions - Navigation

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { ask() }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { answer(nil) }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
    ) { answer(nil) }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { answer(nil) }
}

import WebKit

/// The user agent WebKit puts on this app's pages. WebKit says it only through
/// a page, so an empty one of its own answers, once, when a client first asks.
/// It loads a document first: before that, an iPad's page still names the iPad
/// where every later one names a Mac.
@MainActor
final class WebKitPageUserAgent: NSObject, WKNavigationDelegate {
    // MARK: - Variables

    private var known: String?
    private var reading: Task<String?, Never>?
    private var loading: CheckedContinuation<Void, Never>?

    // MARK: - Actions

    /// The user agent, or nothing when WebKit's process ends before it says.
    /// The next client then asks again.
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
        await withCheckedContinuation { continuation in
            loading = continuation
            webView.loadHTMLString("", baseURL: nil)
        }
        return try? await webView.evaluateJavaScript("navigator.userAgent") as? String
    }

    private func loaded() {
        loading?.resume()
        loading = nil
    }

    // MARK: - Actions - Navigation

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded() }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { loaded() }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
    ) { loaded() }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loaded() }
}

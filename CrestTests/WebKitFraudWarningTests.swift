import WebKit
import XCTest

@testable import Crest

/// What becomes of a page WebKit warns about, with WebKit's own navigations
/// and a stand-in for its warning, which only Apple's service brings up.
@MainActor
final class WebKitFraudWarningTests: XCTestCase {
    // MARK: - Types

    /// Serves `warned:` addresses, each a page of its own.
    private final class Pages: NSObject, WKURLSchemeHandler {
        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            guard let url = task.request.url else { return }
            task.didReceive(
                URLResponse(url: url, mimeType: "text/html", expectedContentLength: -1, textEncodingName: "utf-8"))
            task.didReceive(Data("<title>\(url.lastPathComponent)</title>".utf8))
            task.didFinish()
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
    }

    /// A view whose button answers to it, as WebKit's warning is.
    private final class Warning: NSView {
        init() {
            super.init(frame: .zero)
            addSubview(NSButton(title: "Go Back", target: self, action: nil))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    }

    private final class WebView: WKWebView, WebKitWarnedWebView, WKNavigationDelegate {
        weak var fraudWarning: WebKitFraudWarning?
        /// Stands over the page from the next time WebKit asks to load one.
        var warnsNext = false
        private(set) var isHolding = false
        private(set) var warning: Warning?
        private var warningTitle: String?

        override var title: String? { warningTitle ?? super.title }

        override func didAddSubview(_ subview: NSView) {
            super.didAddSubview(subview)
            fraudWarning?.added(subview)
        }

        override func willRemoveSubview(_ subview: NSView) {
            super.willRemoveSubview(subview)
            fraudWarning?.willRemove(subview)
        }

        func warn() {
            let warning = Warning()
            self.warning = warning
            addSubview(warning)
            warningTitle = "Deceptive Website Warning"
        }

        /// What WebKit does for Go Back.
        func pressGoBack() {
            if backForwardList.currentItem == nil {
                _ = fraudWarning?.takesClose()
            } else {
                stopLoading()
                goBack()
            }
            warning?.removeFromSuperview()
            warningTitle = nil
        }

        /// What WebKit does for the link to the page.
        func pressVisit() {
            warning?.removeFromSuperview()
            warningTitle = nil
        }

        func webView(
            _ webView: WKWebView, decidePolicyFor action: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard fraudWarning?.allows(action.navigationType, to: action.request.url) == true else { return .cancel }
            if warnsNext {
                warnsNext = false
                warn()
            }
            return .allow
        }

        func webView(
            _ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
        ) {
            isHolding =
                fraudWarning?.holds(proceed: { decisionHandler(.allow) }, cancel: { decisionHandler(.cancel) }) == true
            if !isHolding { decisionHandler(.allow) }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation?) {
            fraudWarning?.started()
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) { fraudWarning?.committed() }

        func webView(
            _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error
        ) { fraudWarning?.failed() }
    }

    // MARK: - Variables

    private var webView: WebView!
    private var guarding: WebKitFraudWarning!
    private var closes = 0

    // MARK: - Actions - Setup

    override func setUp() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(Pages(), forURLScheme: "warned")
        webView = WebView(frame: NSRect(x: 0, y: 0, width: 200, height: 200), configuration: configuration)
        webView.navigationDelegate = webView
        guarding = WebKitFraudWarning(webView: webView) { [weak self] in self?.closes += 1 }
    }

    override func tearDown() async throws {
        webView.stopLoading()
        guarding = nil
        webView = nil
    }

    // MARK: - Tests

    func testThePageWaitsAndGoBackWithoutAnEarlierPageClosesIt() async throws {
        try await openWithWarning("bad")
        XCTAssertNil(webView.backForwardList.currentItem)

        webView.pressGoBack()
        try await waitUntil("the page to close") { closes == 1 }
        XCTAssertNil(webView.backForwardList.currentItem)
    }

    func testGoBackStaysOnThePageThePersonWasOn() async throws {
        try await open("first")
        try await open("second")
        try await openWithWarning("bad")

        webView.pressGoBack()
        try await settle()
        XCTAssertEqual(shown, "second")
        XCTAssertEqual(closes, 0)
    }

    func testVisitingOpensThePage() async throws {
        try await open("first")
        try await openWithWarning("bad")
        XCTAssertEqual(shown, "first")

        webView.pressVisit()
        try await waitUntil("the page to open") { shown == "bad" }
        XCTAssertEqual(closes, 0)
    }

    func testAWarningThatGoesWithoutAnAnswerDoesNotOpenThePage() async throws {
        try await open("first")
        try await openWithWarning("bad")

        webView.warning?.removeFromSuperview()
        try await settle()
        XCTAssertEqual(shown, "first")
        XCTAssertFalse(webView.isLoading)
    }

    func testGoBackClosesAPageLoadedAgainWithoutAnEarlierOne() async throws {
        try await open("bad")
        try await openWithWarning("bad")

        webView.pressGoBack()
        try await waitUntil("the page to close") { closes == 1 }
    }

    // MARK: - Actions - Navigation

    private var shown: String? { webView.backForwardList.currentItem?.url.lastPathComponent }

    private func open(_ page: String) async throws {
        webView.load(URLRequest(url: try XCTUnwrap(URL(string: "warned://site/\(page)"))))
        try await waitUntil("\(page) to open") { shown == page && !webView.isLoading }
    }

    private func openWithWarning(_ page: String) async throws {
        webView.warnsNext = true
        webView.load(URLRequest(url: try XCTUnwrap(URL(string: "warned://site/\(page)"))))
        try await waitUntil("\(page) to wait") { webView.isHolding }
    }

    /// Lets WebKit finish what the last press asked of it.
    private func settle() async throws {
        for _ in 0..<3 { _ = try? await webView.evaluateJavaScript("0") }
        try await Task.sleep(for: .milliseconds(200))
    }
}

import WebKit
import XCTest

@testable import Crest

/// A client answers what a page's script asks, and leaves to the person what
/// the page asks before it is left.
@MainActor
final class WebKitDevToolsDialogTests: XCTestCase {
    // MARK: - Actions - Tests

    /// The key press waits for the dialog its script opened, so the answer
    /// can't wait for the key press.
    func testAClientAnswersTheDialogItsOwnKeyPressOpened() async throws {
        let page = AskingPage(
            html: """
                <title>ready</title>
                <script>addEventListener("keydown", () => { document.title = String(confirm("Send?")); })</script>
                """)
        try await waitUntil("the page") { page.webView.title == "ready" && !page.webView.isLoading }

        let inbox = Inbox()
        let client = DevToolsClient(browser: page) { inbox.take($0) }
        client.receive(#"{"id":1,"method":"Target.attachToTarget","params":{"targetId":"tab","flatten":true}}"#)
        try await waitUntil("the session") { inbox.reply(to: 1) != nil }
        let session = try XCTUnwrap(inbox.reply(to: 1)?["sessionId"]?.string)
        client.receive(#"{"id":2,"method":"Page.enable","sessionId":"\#(session)"}"#)
        try await waitUntil("Page.enable") { inbox.reply(to: 2) != nil }
        XCTAssertTrue(WebKitDevToolsDocument.answers(.confirm, in: page.webView))
        XCTAssertFalse(WebKitDevToolsDocument.answers(.beforeUnload, in: page.webView))

        client.receive(
            #"{"id":3,"method":"Input.dispatchKeyEvent","sessionId":"\#(session)","#
                + #""params":{"type":"rawKeyDown","key":"a","code":"KeyA"}}"#)
        try await waitUntil("the dialog") { inbox.event("Page.javascriptDialogOpening") != nil }
        let dialog = try XCTUnwrap(inbox.event("Page.javascriptDialogOpening"))
        XCTAssertEqual(dialog["type"]?.string, "confirm")
        XCTAssertEqual(dialog["frameId"]?.string, "tab")
        XCTAssertEqual(dialog["url"]?.string, "https://example.com/")

        client.receive(
            #"{"id":4,"method":"Page.handleJavaScriptDialog","sessionId":"\#(session)","params":{"accept":true}}"#)
        try await waitUntil("the key press", timeout: .seconds(20)) { inbox.reply(to: 3) != nil }
        let answer = try await page.webView.callAsyncJavaScript("return document.title;", contentWorld: .page)
        XCTAssertEqual(answer as? String, "true")
        client.disconnect()
    }
}

/// What a client was sent.
@MainActor
private final class Inbox {
    // MARK: - Variables

    private var messages: [DevToolsValue] = []

    // MARK: - Actions - Messages

    func take(_ text: String) {
        guard let message = try? JSONDecoder().decode(DevToolsValue.self, from: Data(text.utf8)) else { return }
        messages.append(message)
    }

    func reply(to id: Double) -> DevToolsValue? {
        messages.first { $0["id"] == .number(id) }.flatMap { $0["result"] ?? $0["error"] }
    }

    func event(_ method: String) -> DevToolsValue? {
        messages.first { $0["method"]?.string == method }?["params"]
    }
}

/// A browser with one tab, whose page asks its client.
@MainActor
private final class AskingPage: NSObject, DevToolsBrowsing, WKUIDelegate {
    // MARK: - Variables

    let webView: WKWebView
    let product = "Crest (WebKit)"

    // MARK: - Initializers

    init(html: String) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 200, height: 200), configuration: configuration)
        super.init()
        webView.uiDelegate = self
        webView.loadHTMLString(html, baseURL: URL(string: "https://example.com/"))
    }

    // MARK: - Actions - Dialogs

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        Task { @MainActor in
            let reply = await WebKitDevToolsDocument.askClient(
                type: "confirm", message: message, defaultText: nil, frame: frame, in: webView)
            completionHandler(reply.accepted)
        }
    }

    // MARK: - Actions - Targets

    func userAgent() async -> String { "Crest" }
    func targets() -> [DevToolsTarget] { [DevToolsTarget(id: "tab", title: "Tab", url: "https://example.com/")] }
    func attach(
        _ id: String, events: @escaping @MainActor (DevToolsPageEvent) -> Void
    ) async -> (any DevToolsPageSession)? {
        let document = WebKitDevToolsDocument.shared(
            for: webView, targetID: id, observesPage: false,
            host: WebKitDevToolsDocument.Host(
                navigate: { _ in }, reload: {}, stepHistory: { _ in }, isProtected: { _ in false }))
        return WebKitDevToolsPage(document: document, events: events)
    }
    func openTarget(url: URL, inBackground: Bool) async -> String? { nil }
    func closeTarget(_ id: String) -> Bool { false }
    func activateTarget(_ id: String) -> Bool { false }
    func releaseSessions() {}
}

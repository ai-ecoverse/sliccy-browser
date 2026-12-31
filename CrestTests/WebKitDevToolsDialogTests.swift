import WebKit
import XCTest

@testable import Crest

/// A client answers what a page's script asks, and only hears of what the page
/// asks the person before it is left.
@MainActor
final class WebKitDevToolsDialogTests: XCTestCase {
    // MARK: - Actions - Tests

    /// The key press waits for the dialog its script opened, so the answer
    /// can't wait for the key press.
    func testAClientAnswersTheDialogItsOwnKeyPressOpened() async throws {
        let (page, inbox) = (AskingPage(asksToLeave: false), Inbox())
        let client = DevToolsClient(browser: page) { inbox.take($0) }
        let session = try await attach(client, to: page, inbox)
        XCTAssertTrue(WebKitDevToolsDocument.answers(.confirm, in: page.webView))
        XCTAssertFalse(WebKitDevToolsDocument.answers(.beforeUnload, in: page.webView))

        let dialog = try await pressKey(client, session, inbox)
        XCTAssertEqual(dialog["type"]?.string, "confirm")
        XCTAssertEqual(dialog["frameId"]?.string, "tab")
        // A client refuses a dialog of another address than the document's.
        XCTAssertEqual(dialog["url"]?.string, "https://example.com/draft")

        client.receive(
            #"{"id":4,"method":"Page.handleJavaScriptDialog","sessionId":"\#(session)","params":{"accept":true}}"#)
        try await waitUntil("the key press", timeout: .seconds(20)) { inbox.reply(to: 3) != nil }
        let answer = try await page.webView.callAsyncJavaScript("return document.title;", contentWorld: .page)
        XCTAssertEqual(answer as? String, "true")
        client.disconnect()
    }

    func testANavigationThePersonDeclinesIsReportedAsCancelled() async throws {
        let (page, inbox) = (AskingPage(asksToLeave: true), Inbox())
        let client = DevToolsClient(browser: page) { inbox.take($0) }
        let session = try await attach(client, to: page, inbox)

        let question = try await navigate(client, session, inbox)
        XCTAssertEqual(question["type"]?.string, "beforeunload")
        XCTAssertEqual(question["hasBrowserHandler"], .bool(true))
        XCTAssertEqual(question["frameId"]?.string, "tab")
        XCTAssertEqual(question["url"]?.string, "https://example.com/draft")

        client.receive(
            #"{"id":4,"method":"Page.handleJavaScriptDialog","sessionId":"\#(session)","params":{"accept":true}}"#)
        try await waitUntil("the refusal") { inbox.reply(to: 4) != nil }
        XCTAssertEqual(inbox.reply(to: 4)?["data"]?.string, "person-answers")
        XCTAssertNil(inbox.event("Page.javascriptDialogClosed"))
        XCTAssertNil(inbox.reply(to: 3))

        page.answerAsThePerson?(false, nil)
        XCTAssertEqual(inbox.event("Page.javascriptDialogClosed")?["result"], .bool(false))
        try await waitUntil("the navigation") { inbox.reply(to: 3) != nil }
        XCTAssertEqual(
            inbox.reply(to: 3), .object(["frameId": .string("tab"), "errorText": .string("net::ERR_ABORTED")]))
        client.disconnect()
    }

    /// The wait is longer than a load has to start, after which one that never
    /// did counts as a move within the document.
    func testANavigationThePersonHasYetToAnswerIsNotReportedAsDone() async throws {
        let (page, inbox) = (AskingPage(asksToLeave: true, personWait: .seconds(3)), Inbox())
        let client = DevToolsClient(browser: page) { inbox.take($0) }
        let session = try await attach(client, to: page, inbox)

        _ = try await navigate(client, session, inbox)
        try await waitUntil("the navigation") { inbox.reply(to: 3) != nil }
        XCTAssertEqual(inbox.reply(to: 3)?["data"]?.string, "person-answers")
        XCTAssertNil(inbox.event("Page.javascriptDialogClosed"))
        page.answerAsThePerson?(false, nil)
        client.disconnect()
    }

    // MARK: - Actions - Clients

    /// Attaches `client` to `page`, once it loaded, and has it listen.
    private func attach(_ client: DevToolsClient, to page: AskingPage, _ inbox: Inbox) async throws -> String {
        try await waitUntil("the page") { page.webView.title == "ready" && !page.webView.isLoading }
        client.receive(#"{"id":1,"method":"Target.attachToTarget","params":{"targetId":"tab","flatten":true}}"#)
        try await waitUntil("the session") { inbox.reply(to: 1) != nil }
        let session = try XCTUnwrap(inbox.reply(to: 1)?["sessionId"]?.string)
        client.receive(#"{"id":2,"method":"Page.enable","sessionId":"\#(session)"}"#)
        try await waitUntil("Page.enable") { inbox.reply(to: 2) != nil }
        return session
    }

    /// Presses a key in the page, and answers with the dialog that opens.
    private func pressKey(_ client: DevToolsClient, _ session: String, _ inbox: Inbox) async throws -> DevToolsValue {
        client.receive(
            #"{"id":3,"method":"Input.dispatchKeyEvent","sessionId":"\#(session)","#
                + #""params":{"type":"rawKeyDown","key":"a","code":"KeyA"}}"#)
        return try await openedDialog(inbox)
    }

    /// Sends the page elsewhere, and answers with the question it asks first.
    private func navigate(_ client: DevToolsClient, _ session: String, _ inbox: Inbox) async throws -> DevToolsValue {
        client.receive(
            #"{"id":3,"method":"Page.navigate","sessionId":"\#(session)","#
                + #""params":{"url":"https://example.com/next"}}"#)
        return try await openedDialog(inbox)
    }

    private func openedDialog(_ inbox: Inbox) async throws -> DevToolsValue {
        try await waitUntil("the dialog") { inbox.event("Page.javascriptDialogOpening") != nil }
        return try XCTUnwrap(inbox.event("Page.javascriptDialogOpening"))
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

/// A browser with one tab, whose page asks something at each key press. One that
/// `asksToLeave` asks the person before it goes on to `/next`, for whom the test
/// answers.
@MainActor
private final class AskingPage: NSObject, DevToolsBrowsing, WKUIDelegate, WKNavigationDelegate {
    // MARK: - Variables

    let webView: WKWebView
    let product = "Crest (WebKit)"
    private let asksToLeave: Bool
    private let personWait: Duration
    private(set) var answerAsThePerson: (@MainActor (Bool, String?) -> Void)?

    // MARK: - Initializers

    init(asksToLeave: Bool, personWait: Duration = .seconds(10)) {
        self.asksToLeave = asksToLeave
        self.personWait = personWait
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 200, height: 200), configuration: configuration)
        super.init()
        webView.uiDelegate = self
        webView.navigationDelegate = self
        webView.loadHTMLString(
            """
            <title>ready</title>
            <script>
                history.replaceState(null, "", "/draft");
                addEventListener("keydown", () => { document.title = String(confirm("Send?")); });
            </script>
            """, baseURL: URL(string: "https://example.com/"))
    }

    // MARK: - Actions - Dialogs

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        if asksToLeave {
            answerAsThePerson = WebKitDevToolsDocument.reportingLeaveQuestion(message, frame: frame, in: webView) {
                leaving, _ in completionHandler(leaving)
            }
            return
        }
        Task { @MainActor in
            let reply = await WebKitDevToolsDocument.askClient(
                type: "confirm", message: message, defaultText: nil, frame: frame, in: webView)
            completionHandler(reply.accepted)
        }
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard asksToLeave, navigationAction.request.url?.path == "/next" else { return .allow }
        let leaves = try? await webView.evaluateJavaScript("confirm('Leave?')") as? Bool
        return leaves == true ? .allow : .cancel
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
                navigate: { [weak self] url in self?.webView.load(URLRequest(url: url)) }, reload: {},
                stepHistory: { _ in }, isProtected: { _ in false }), personWait: personWait)
        return WebKitDevToolsPage(document: document, events: events)
    }
    func openTarget(url: URL, inBackground: Bool) async -> String? { nil }
    func closeTarget(_ id: String) -> Bool { false }
    func activateTarget(_ id: String) -> Bool { false }
    func releaseSessions() {}
}

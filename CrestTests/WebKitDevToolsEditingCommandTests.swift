import WebKit
import XCTest

@testable import Crest

/// A DevTools client sends a Mac's shortcut as a key press that names the
/// editing command it stands for. The page's own key handler comes first, and
/// the clipboard stays out of a client's reach.
@MainActor
final class WebKitDevToolsEditingCommandTests: XCTestCase {
    // MARK: - Variables

    private var webView: WKWebView!
    /// Never shown. WebKit undoes edits through its window's undo manager.
    private var window: NSWindow!

    // MARK: - Actions - Fixtures

    /// A text area holding "one", with the runtime a DevTools session runs in
    /// the document.
    override func setUp() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = BrowserDesktopWebView(
            frame: CGRect(x: 0, y: 0, width: 200, height: 200), configuration: configuration)
        window = NSWindow(contentRect: webView.frame, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = webView
        let runtime = try WebKitDevToolsRuntime.documentStartSource(
            key: "devtools", handler: "none", context: 1, nodeSpan: 1000, frame: "frame")
        _ = try await webView.callAsyncJavaScript(
            """
            document.body.innerHTML = "<textarea></textarea>";
            document.querySelector("textarea").focus();
            document.execCommand("insertText", false, "one");
            """ + "\n" + runtime, contentWorld: .page)
    }

    override func tearDown() async throws {
        window.close()
    }

    /// Presses a key that names `commands`, as Playwright does on a Mac.
    private func press(_ commands: String...) async throws {
        _ = try await webView.callAsyncJavaScript(
            """
            const press = { type: "rawKeyDown", key: "a", code: "KeyA", modifiers: 4, commands };
            return await globalThis.devtools.key(press) !== null;
            """, arguments: ["commands": commands], contentWorld: .page)
    }

    private func page(_ expression: String) async throws -> String? {
        try await webView.callAsyncJavaScript(
            "const field = document.querySelector('textarea'); return String(\(expression));", contentWorld: .page)
            as? String
    }

    // MARK: - Actions - Tests

    func testAShortcutsEditingCommandEditsTheField() async throws {
        try await press("selectAll")
        let selected = try await page("field.value.slice(field.selectionStart, field.selectionEnd)")
        XCTAssertEqual(selected, "one")

        try await press("undo")
        let undone = try await page("field.value")
        XCTAssertEqual(undone, "")

        try await press("redo")
        let redone = try await page("field.value")
        XCTAssertEqual(redone, "one")
    }

    /// A client types in background tabs, which are in no window. What it does
    /// there and what a person does in the window stay apart.
    func testAPageInNoWindowUndoesOnlyWhatWasDoneThere() async throws {
        window.contentView = nil
        // Typing that goes on where the last stopped is one step with it.
        _ = try await page("(field.setSelectionRange(0, 0), field.setSelectionRange(3, 3))")
        _ = try await page("document.execCommand('insertText', false, 'two')")
        try await press("undo")
        let undone = try await page("field.value")
        XCTAssertEqual(undone, "one")
        try await press("undo")
        let kept = try await page("field.value")
        XCTAssertEqual(kept, "one")
        try await press("redo")
        let redone = try await page("field.value")
        XCTAssertEqual(redone, "onetwo")

        window.contentView = webView
        try await press("undo")
        let shown = try await page("field.value")
        XCTAssertEqual(shown, "onetwo")
    }

    func testAPageThatHandlesTheKeyKeepsTheCommandFromRunning() async throws {
        _ = try await page("(addEventListener('keydown', (event) => event.preventDefault()), 1)")
        try await press("selectAll")
        let selected = try await page("field.value.slice(field.selectionStart, field.selectionEnd)")
        XCTAssertEqual(selected, "")
    }

    func testClipboardCommandsDoNotRun() async throws {
        try await press("selectAll")
        _ = try await page(
            "(['cut', 'copy', 'paste'].forEach((kind) => addEventListener(kind, () => { window.reached = kind; })), 1)")
        for command in ["cut", "copy", "paste"] { try await press(command) }
        let reached = try await page("window.reached")
        XCTAssertEqual(reached, "undefined")
        let value = try await page("field.value")
        XCTAssertEqual(value, "one")
    }
}

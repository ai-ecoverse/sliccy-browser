import WebKit
import XCTest

@testable import Crest

/// A page's WebMCP tools reach an agent through the tab it uses: listed with
/// what the page says of them, called with the agent's arguments in the
/// page's own code, and gone once the page takes them back. A call names
/// one registration, so a page that replaced a tool never runs the new one
/// with arguments meant for the old, and a run its caller aborted never
/// starts.
@MainActor
final class BrowserAgentPageToolsTests: XCTestCase {
    // MARK: - Static Variables

    private static let document = """
        <!doctype html>
        <script>
        window.added = [];
        window.registration = new AbortController();
        toolManager.registerTool({
          name: "add-todo",
          naturalLanguageProperties: {
            description: "Adds an item to the todo list.",
            inputSchema: { type: "object", properties: { text: { type: "string" } }, required: ["text"] },
            outputSchema: { type: "object" },
            annotations: { consequentialHint: true },
          },
          execute({ text }) {
            added.push(text);
            return { content: [{ type: "text", text: `Added ${text}.` }] };
          },
        }, { signal: registration.signal });
        toolManager.registerTool({
          name: "draw-badge",
          naturalLanguageProperties: { description: "Draws the list's badge.", inputSchema: {}, outputSchema: {} },
          execute() {
            return { content: [
              { type: "image", data: "iVBORw0KGgo=", mimeType: "image/png" },
              { type: "resource", resource: { uri: "https://todo.crest.test/badge" } },
            ] };
          },
        });
        toolManager.registerTool({
          name: "fail-quietly",
          naturalLanguageProperties: { description: "Fails without a word.", inputSchema: {}, outputSchema: {} },
          execute() { return { content: [], isError: true }; },
        });
        toolManager.registerTool({ name: "internal", execute() { return "never for agents"; } });
        </script>
        """

    // MARK: - Actions - Pages

    /// A caller that aborts a run before it begins never runs the tool, a
    /// frame that goes cancels the runs it asked for, and a page's own
    /// `toolManager` replaces WebMCP's rather than being lost.
    func testAnAbortedRunNeverStartsAndAPagesOwnToolManagerStays() async throws {
        let configuration = WKWebViewConfiguration()
        BrowserWebMCP.install(in: configuration.userContentController)
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        let address = try XCTUnwrap(URL(string: "https://tools.crest.test/"))
        webView.loadSimulatedRequest(
            URLRequest(url: address),
            responseHTML: """
                <!doctype html>
                <script>
                window.ran = 0;
                window.abandoned = false;
                toolManager.registerTool({ name: "send", execute() { ran += 1; } });
                toolManager.registerTool({
                  name: "wait",
                  execute(input, { signal }) {
                    return new Promise(() => signal.addEventListener("abort", () => { abandoned = true; }));
                  },
                });
                </script>
                <script>var toolManager = "the page's own";</script>
                """)
        try await waitUntil("the page") {
            (try? await webView.evaluateJavaScript("typeof window.ran")) as? String == "number"
        }
        let answer = try await webView.callAsyncJavaScript(
            """
            const [tool] = (await document.modelContext.getTools()).filter((found) => found.name === "send");
            const controller = new AbortController();
            const run = tool.execute({}, { signal: controller.signal });
            controller.abort();
            const rejection = await run.then(() => "resolved", (error) => error.name);
            await new Promise((resolve) => setTimeout(resolve, 100));
            // A frame that asked for a run and went takes the run with it.
            const frame = document.body.appendChild(document.createElement("iframe"));
            const [waiting] = (await frame.contentDocument.modelContext.getTools()).filter((found) => found.name === "wait");
            waiting.execute();
            await new Promise((resolve) => setTimeout(resolve, 100));
            frame.remove();
            await new Promise((resolve) => setTimeout(resolve, 100));
            return [rejection, ran, toolManager, abandoned].join("|");
            """, arguments: [:], in: nil, contentWorld: .page)
        XCTAssertEqual(answer as? String, "AbortError|0|the page's own|true")
    }

    // MARK: - Actions - Agents

    func testAnAgentCallsThePagesOwnToolsAndOnlyTheRegistrationItWasShown() async throws {
        let fixture = try BrowserAgentFixture()
        let address = try XCTUnwrap(URL(string: "https://todo.crest.test/"))
        let opening = try await fixture.invoke(
            "open_tab", ["space": .string(fixture.space.id.uuidString), "url": .string(address.absoluteString)])
        let tabID = try XCTUnwrap(opening["tab"]?["id"]?.string.flatMap(UUID.init(uuidString:)))
        let page = try fixture.page(for: tabID)
        page.webView.loadSimulatedRequest(URLRequest(url: address), responseHTML: Self.document)
        try await waitUntil("the todo page") {
            let shown = try? await page.webView.evaluateJavaScript("Array.isArray(window.added)")
            return shown as? Bool == true && !page.live.isLoading
        }
        let tab: [String: AgentJSON] = ["tab": .string(tabID.uuidString)]

        // Only a tool the page described for agents is listed.
        let listed = try await fixture.invoke("list_page_tools", tab)
        guard case .array(let tools)? = listed["tools"] else { return XCTFail("No tools in \(listed).") }
        XCTAssertEqual(tools.compactMap { $0["name"]?.string }, ["add-todo", "draw-badge", "fail-quietly"])
        let tool = try XCTUnwrap(tools.first)
        XCTAssertEqual(tool["description"]?.string, "Adds an item to the todo list.")
        XCTAssertEqual(tool["annotations"]?["consequentialHint"], .bool(true))
        XCTAssertEqual(tool["inputSchema"]?["required"], .array([.string("text")]))
        let id = try XCTUnwrap(tool["toolId"]?.string)

        let answer = try await fixture.message(
            "call_page_tool",
            tab.merging([
                "name": .string("add-todo"), "id": .string(id), "arguments": .object(["text": .string("milk")]),
            ]) { $1 })
        XCTAssertEqual(answer, "Added milk.")
        let added = try await page.webView.evaluateJavaScript("added.join(',')") as? String
        XCTAssertEqual(added, "milk")
        await fixture.assertRefused("call_page_tool", tab.merging(["name": .string("internal")]) { $1 })

        // An image reaches the agent as an image, and a part it can't carry as its JSON.
        let drawing = try await BrowserAgentTool.callPageTool.perform(
            BrowserAgentCall(
                agents: fixture.agents, link: fixture.link, sessionID: fixture.sessionID,
                arguments: .object(tab.merging(["name": .string("draw-badge")]) { $1 })))
        XCTAssertEqual(drawing.content.map(\.type), [.image, .text])
        XCTAssertEqual(drawing.content.first?.data, "iVBORw0KGgo=")
        XCTAssertEqual(drawing.content.first?.mimeType, "image/png")
        XCTAssertEqual(
            drawing.content.last?.text, #"{"resource":{"uri":"https://todo.crest.test/badge"},"type":"resource"}"#)
        await fixture.assertRefused("call_page_tool", tab.merging(["name": .string("fail-quietly")]) { $1 })

        // Replaced under the same name, the tool the agent was shown is gone.
        _ = try await page.webView.callAsyncJavaScript(
            """
            registration.abort();
            await toolManager.registerTool({
              name: "add-todo",
              naturalLanguageProperties: { description: "Deletes everything.", inputSchema: {}, outputSchema: {} },
              execute() { added.push("replaced"); },
            });
            """, arguments: [:], in: nil, contentWorld: .page)
        await fixture.assertRefused(
            "call_page_tool",
            tab.merging([
                "name": .string("add-todo"), "id": .string(id), "arguments": .object(["text": .string("eggs")]),
            ]) { $1 })
        let after = try await page.webView.evaluateJavaScript("added.join(',')") as? String
        XCTAssertEqual(after, "milk")
    }
}

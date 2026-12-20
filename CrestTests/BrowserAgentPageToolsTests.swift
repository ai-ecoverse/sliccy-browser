import WebKit
import XCTest

@testable import Crest

/// A page's WebMCP tools reach an agent through the tab it uses: listed with
/// what the page says of them, called with the agent's arguments in the
/// page's own code, and gone once the page takes them back. A call names
/// one registration, so a page that replaced a tool never runs the new one
/// with arguments meant for the old.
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
        toolManager.registerTool({ name: "internal", execute() { return "never for agents"; } });
        </script>
        """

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
        XCTAssertEqual(tools.compactMap { $0["name"]?.string }, ["add-todo"])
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

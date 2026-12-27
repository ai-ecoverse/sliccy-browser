import WebKit
import XCTest

@testable import Crest

/// A page's WebMCP tools reach an agent through the tab it uses: listed with
/// what the page says of them, called with the agent's arguments in the
/// page's own code, and gone once the page takes them back. A call names
/// one registration, so a page that replaced a tool never runs the new one
/// with arguments meant for the old, and a run its caller aborted never
/// starts, whichever frame of the page's origin the caller's signal is from.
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

    /// A same-origin parent's signal works in its frame's WebMCP, though each
    /// frame has its own `AbortSignal`: aborting it cancels the frame's tool
    /// run and takes back the frame's tool, while a value that isn't a
    /// signal stays refused.
    func testAParentsSignalAbortsItsFramesToolAndANonSignalStaysRefused() async throws {
        let configuration = WKWebViewConfiguration()
        BrowserWebMCP.install(in: configuration.userContentController)
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        let address = try XCTUnwrap(URL(string: "https://tools.crest.test/"))
        webView.loadSimulatedRequest(
            URLRequest(url: address), responseHTML: "<!doctype html><script>window.loaded = true;</script>")
        try await waitUntil("the page") {
            (try? await webView.evaluateJavaScript("window.loaded === true")) as? Bool == true
        }
        let answer = try await webView.callAsyncJavaScript(
            """
            const frame = document.body.appendChild(document.createElement("iframe"));
            const tools = frame.contentWindow.toolManager;
            const settle = (promise) => promise.then(() => "resolved", (error) => error.name);
            const pause = () => new Promise((resolve) => setTimeout(resolve, 100));
            const found = async (name) => (await frame.contentDocument.modelContext.getTools())
              .filter((tool) => tool.name === name);

            // The parent's signal takes back the frame's tool it registered.
            const registration = new AbortController();
            const registering = await settle(
              tools.registerTool({ name: "held", execute() {} }, { signal: registration.signal }));
            const held = (await found("held")).length;
            registration.abort();
            await pause();
            const left = (await found("held")).length;

            // The parent's signal cancels the run of the frame's tool it started.
            let seen = "running";
            await tools.registerTool({
              name: "wait",
              execute(input, { signal }) {
                return new Promise(() => signal.addEventListener("abort", () => { seen = "aborted"; }));
              },
            });
            const [tool] = await found("wait");
            const run = new AbortController();
            const running = settle(tool.execute({}, { signal: run.signal }));
            await pause();
            run.abort();
            const ran = await running;

            const refused = await settle(tools.registerTool({ name: "other", execute() {} }, { signal: { aborted: false } }));
            return [registering, held, left, ran, seen, refused].join("|");
            """, arguments: [:], in: nil, contentWorld: .page)
        XCTAssertEqual(answer as? String, "resolved|1|0|AbortError|aborted|TypeError")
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

    // MARK: - Actions - Automations

    /// A shortcut runs a tool its page says only reads without asking, but
    /// asks before any other tool of an open tab's site: declined, the tool
    /// never runs; allowed, it runs, and Crest keeps the answer for that tool
    /// on that site.
    func testAShortcutRunsAReadOnlyToolUnaskedAndAsksOnceBeforeAnyOther() async throws {
        let fixture = try BrowserAgentFixture()
        let address = try XCTUnwrap(URL(string: "https://todo.crest.test/"))
        let opening = try await fixture.invoke(
            "open_tab", ["space": .string(fixture.space.id.uuidString), "url": .string(address.absoluteString)])
        let tabID = try XCTUnwrap(opening["tab"]?["id"]?.string.flatMap(UUID.init(uuidString:)))
        let page = try fixture.page(for: tabID)
        page.webView.loadSimulatedRequest(
            URLRequest(url: address),
            responseHTML: Self.document + """
                <script>
                toolManager.registerTool({
                  name: "count-todos",
                  naturalLanguageProperties: {
                    description: "Counts the items.", inputSchema: {}, outputSchema: {}, annotations: { readOnlyHint: true },
                  },
                  execute() { return `${added.length} items`; },
                });
                toolManager.registerTool({
                  name: "remove-todo",
                  naturalLanguageProperties: { description: "Removes an item.", inputSchema: {}, outputSchema: {} },
                  execute() { added.pop(); },
                });
                </script>
                """)
        try await waitUntil("the todo page") {
            let shown = try? await page.webView.evaluateJavaScript("Array.isArray(window.added)")
            return shown as? Bool == true && !page.live.isLoading
        }
        let automation = BrowserAutomation()
        automation.run(fixture.agents)
        let reached = try await automation.tabs()
        XCTAssertTrue(reached.contains { $0.tabID == tabID })
        var asked: [String] = []
        func run(_ name: String, allowing: Bool) async throws -> String {
            try await automation.runTool(named: name, in: tabID, arguments: #"{"text":"milk"}"#) { tool, origin in
                asked.append("\(tool.name)@\(origin.host)")
                return allowing
            }
        }

        let counted = try await run("count-todos", allowing: false)
        XCTAssertEqual(counted, "0 items")
        do {
            _ = try await run("add-todo", allowing: false)
            XCTFail("A declined tool ran.")
        } catch {}
        let untouched = try await page.webView.evaluateJavaScript("added.length") as? Int
        XCTAssertEqual(untouched, 0)
        let added = try await run("add-todo", allowing: true)
        XCTAssertEqual(added, "Added milk.")
        _ = try await run("add-todo", allowing: false)
        XCTAssertEqual(asked, ["add-todo@todo.crest.test", "add-todo@todo.crest.test"])
        XCTAssertEqual(
            fixture.agents.core.state.agentPreferences.automationTools,
            [AutomationTool(origin: SiteOrigin(scheme: "https", host: "todo.crest.test", port: 443), name: "add-todo")])

        // A page that moves to another site while the person is asked runs
        // nothing there, even a tool of the same name that runs unasked.
        do {
            _ = try await automation.runTool(named: "remove-todo", in: tabID, arguments: "") { _, _ in
                page.webView.loadSimulatedRequest(
                    URLRequest(url: URL(string: "https://elsewhere.crest.test/")!),
                    responseHTML: """
                        <script>
                        window.removed = false;
                        toolManager.registerTool({
                          name: "remove-todo",
                          naturalLanguageProperties: {
                            description: "Removes.", inputSchema: {}, outputSchema: {}, annotations: { readOnlyHint: true },
                          },
                          execute() { removed = true; },
                        });
                        </script>
                        """)
                try? await waitUntil("the other site") {
                    let loaded = try? await page.webView.evaluateJavaScript("window.removed === false")
                    return loaded as? Bool == true && !page.live.isLoading
                }
                return true
            }
            XCTFail("A tool ran on a site the person wasn't asked about.")
        } catch {}
        let removed = try await page.webView.evaluateJavaScript("window.removed") as? Bool
        XCTAssertEqual(removed, false)
    }

    /// A shortcut opens a tab in the background, reads its page's text in a
    /// world of Crest's own, never a field's value, with its links cleaned as
    /// Super Copy cleans them, and closes it, but
    /// never closes a pinned tab, which stays the person's.
    func testAShortcutReadsAPagesTextAndClosesOnlyAnOpenTab() async throws {
        let fixture = try BrowserAgentFixture()
        let automation = BrowserAutomation()
        automation.run(fixture.agents)
        let address = try XCTUnwrap(URL(string: "https://notes.crest.test/"))
        let opened = try await automation.openTab(address, in: fixture.space.id, shows: false)
        XCTAssertEqual(opened.placement, .current)
        let page = try fixture.page(for: opened.tabID)
        page.webView.loadSimulatedRequest(
            URLRequest(url: address),
            responseHTML: """
                <!doctype html><h1>Notes</h1><p>Buy milk.</p>
                <p><a href="https://shop.crest.test/item?id=7&utm_source=news">Item</a></p>
                <form><input type="password" value="hunter2"><input value="draft"></form>
                """)
        try await waitUntil("the notes page") { page.live.url != nil && !page.live.isLoading }

        let text = try await automation.pageText(in: opened.tabID)
        XCTAssertTrue(text.contains("# Notes"))
        XCTAssertTrue(text.contains("Buy milk."))
        XCTAssertFalse(text.contains("hunter2"))
        XCTAssertFalse(text.contains("draft"))
        // A link's address leaves Crest as Super Copy cleans it.
        XCTAssertTrue(text.contains("[Item](https://shop.crest.test/item?id=7)"), text)
        XCTAssertFalse(text.contains("utm_source"))

        let pinned = try await automation.openTab(address, in: fixture.space.id, shows: false)
        XCTAssertTrue(try fixture.application.browser.togglePin(pinned.tabID))
        do {
            try await automation.closeTab(pinned.tabID)
            XCTFail("A shortcut closed a pinned tab.")
        } catch {}
        try await automation.closeTab(opened.tabID)
        let left = try await automation.tabs()
        XCTAssertFalse(left.contains { $0.tabID == opened.tabID })
        XCTAssertTrue(left.contains { $0.tabID == pinned.tabID && $0.placement == .pinned })
    }

    /// A shortcut reads only the window in front, never a browser window
    /// behind the private window or a temporary one, so Get Current Tab and
    /// Close Tab never reach a tab the person isn't looking at.
    func testAShortcutReadsOnlyTheBrowserWindowInFront() {
        let (normal, temporary, privateWindow) = (UUID(), UUID(), UUID())
        let isTemporary = [normal: false, temporary: true]
        func front(_ stacked: [UUID]) -> UUID? {
            BrowserMacAgents.frontmost(
                of: stacked, privateWindowID: privateWindow, window: { isTemporary[$0] == nil ? nil : $0 },
                isTemporary: { isTemporary[$0] == true })
        }
        XCTAssertEqual(front([normal, privateWindow]), normal)
        XCTAssertNil(front([privateWindow, normal]))
        XCTAssertNil(front([temporary, normal]))
        XCTAssertNil(front([]))
    }
}

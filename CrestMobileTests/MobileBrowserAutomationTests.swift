import WebKit
import XCTest

@testable import CrestMobile

/// A shortcut reaches a tab's page in a Space no window shows, which loads
/// for it beside the one on screen, runs a tool its page says only reads
/// without asking, and reads the page's text.
@MainActor
final class MobileBrowserAutomationTests: XCTestCase {
    func testAShortcutRunsAReadOnlyToolInASpaceNoWindowShows() async throws {
        let shown = Self.space(index: 61, url: nil)
        let hidden = Self.space(index: 62, url: URL(string: "https://notes.crest.test/"))
        let browser = BrowserStore.hostingPages(
            SessionState.Seed(spaces: [shown, hidden]), showing: shown.id,
            tabs: [shown.id: shown.tabs[0].id, hidden.id: hidden.tabs[0].id])
        let pages = MobileBrowserPageStore(browser: browser, usesEphemeralWebsiteDataStores: true)
        let registry = MobileBrowserPageStoreRegistry(primary: pages)
        let tabID = hidden.tabs[0].id
        let space = try XCTUnwrap(browser.spaceModels.first { $0.id == hidden.id })
        let page = try XCTUnwrap(pages.prepareResidentPage(for: tabID, in: space))
        page.webView.loadSimulatedRequest(
            URLRequest(url: try XCTUnwrap(URL(string: "https://notes.crest.test/"))),
            responseHTML: """
                <!doctype html>
                <p>Three notes</p>
                <script>
                toolManager.registerTool({
                  name: "count-notes",
                  naturalLanguageProperties: {
                    description: "Counts the notes.", inputSchema: {}, outputSchema: {},
                    annotations: { readOnlyHint: true },
                  },
                  execute() { return { content: [{ type: "text", text: "3 notes" }] }; },
                });
                </script>
                """)
        try await waitUntil("the notes page") { page.live.url != nil && !page.live.isLoading }

        let automation = BrowserAutomation()
        automation.run(
            MobileBrowserAutomation(core: browser.core, stores: registry, spaceAccess: BrowserSpaceAccessController()))
        let reached = try await automation.tabs()
        XCTAssertTrue(reached.contains { $0.tabID == tabID && $0.spaceID == hidden.id })
        let tools = try await automation.tools(in: tabID)
        XCTAssertEqual(tools.map(\.name), ["count-notes"])
        XCTAssertEqual(tools.first?.isReadOnly, true)
        let answer = try await automation.runTool(named: "count-notes", in: tabID, arguments: "") { _, _ in
            XCTFail("A read-only tool asked.")
            return false
        }
        XCTAssertEqual(answer, "3 notes")
        let text = try await automation.pageText(in: tabID)
        XCTAssertEqual(text, "Three notes")
    }

    private static func space(index: Int, url: URL?) -> SpaceState.Seed {
        SpaceState.Seed(
            id: UUID(fixed: index * 10 + 2), profileID: UUID(fixed: index * 10 + 3), name: "Space \(index)",
            symbol: "circle", accent: .indigo, folders: [],
            tabs: [
                TabState.Seed(
                    id: UUID(fixed: index * 10 + 1), title: "Tab", url: url, symbol: "globe", placement: .current)
            ])
    }
}

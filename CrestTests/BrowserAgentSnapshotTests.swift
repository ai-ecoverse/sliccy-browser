import WebKit
import XCTest

@testable import Crest

/// An agent reads what the person can see, and what it acts on is where the
/// person sees it, also where the page groups things in elements that have no
/// box of their own.
@MainActor
final class BrowserAgentSnapshotTests: XCTestCase {
    // MARK: - Static Variables

    /// Each part the person cannot see says "Unseen".
    private static let document = """
        <!doctype html>
        <title>Wrappers</title>
        <style>.contents { display: contents; }</style>
        <div class="contents"><h2>Inside</h2><input aria-label="Secret" type="password" value="hunter2"></div>
        <div class="contents" style="visibility: hidden"><button>Unseen by visibility</button></div>
        <div style="display: none"><div class="contents"><button>Unseen by ancestor</button></div></div>
        <div class="contents" aria-hidden="true"><button>Unseen by label</button></div>
        <input class="contents" aria-label="Unseen field">
        <filled-card>Given words</filled-card>
        <empty-card></empty-card>
        <div style="height: 3000px"></div>
        <a class="contents" href="#card"><div style="width: 200px; height: 40px">Card</div></a>
        <p>Read <a class="contents" href="#words">Words</a></p>
        <div style="height: 3000px"></div>
        <script>
          for (const [name, words] of [["filled-card", "Unseen default"], ["empty-card", "Shown default"]]) {
            customElements.define(name, class extends HTMLElement {
              constructor() { super(); this.attachShadow({ mode: "open" }).innerHTML = `<slot>${words}</slot>`; }
            });
          }
        </script>
        """

    // MARK: - Actions - Agents

    func testAnAgentReadsAndClicksWhatWrappersWithoutABoxHold() async throws {
        let fixture = try BrowserAgentFixture()
        let address = try XCTUnwrap(URL(string: "https://wrappers.crest.test/"))
        let opening = try await fixture.invoke(
            "open_tab", ["space": .string(fixture.space.id.uuidString), "url": .string(address.absoluteString)])
        let tabID = try XCTUnwrap(opening["tab"]?["id"]?.string.flatMap(UUID.init(uuidString:)))
        let page = try fixture.page(for: tabID)
        page.webView.loadSimulatedRequest(URLRequest(url: address), responseHTML: Self.document)
        try await waitUntil("the page") {
            let shown = try? await page.webView.evaluateJavaScript("document.title === 'Wrappers'")
            return shown as? Bool == true && !page.live.isLoading
        }
        let tab: [String: AgentJSON] = ["tab": .string(tabID.uuidString)]
        let outline = try await fixture.message("take_snapshot", tab)

        for shown in ["heading \"Inside\"", "Given words", "Shown default", "link \"Card\"", "link \"Words\""] {
            XCTAssertTrue(outline.contains(shown), "The outline should hold \(shown): \(outline)")
        }
        XCTAssertFalse(outline.contains("Unseen"), "The outline holds what the page does not show: \(outline)")
        XCTAssertFalse(outline.contains("hunter2"), "The outline must never hold a password.")

        for (name, address) in [("Card", "#card"), ("Words", "#words")] {
            let uid = try XCTUnwrap(Self.uid(of: name, in: outline))
            _ = try await fixture.message("click", tab.merging(["uid": .string(uid)]) { $1 })
            try await waitUntil("the click on \(name)") {
                try await page.webView.evaluateJavaScript("location.hash") as? String == address
            }
        }
    }

    // MARK: - Mutators

    /// The uid the agent's outline gives the element named `name`.
    private static func uid(of name: String, in outline: String) -> String? {
        let marker = "\"\(name)\" [uid="
        guard let start = outline.range(of: marker)?.upperBound,
            let end = outline[start...].firstIndex(of: "]")
        else { return nil }
        return String(outline[start..<end])
    }
}

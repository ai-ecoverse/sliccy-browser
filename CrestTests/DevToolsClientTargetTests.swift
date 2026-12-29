import XCTest

@testable import Crest

/// Clients ask what they are connected to before they close or select a tab,
/// and refuse to when the answer isn't what the protocol says.
@MainActor
final class DevToolsClientTargetTests: XCTestCase {
    // MARK: - Actions - Tests

    func testTargetInfoWithoutATargetMeansTheOneAsked() async throws {
        let answers = Answers()
        let client = DevToolsClient(browser: OneTabBrowser()) { answers.take($0) }

        let browser = await answers.to(#"{"id":1,"method":"Target.getTargetInfo","params":{}}"#, from: client)
        XCTAssertEqual(browser["targetInfo"]?["type"]?.string, "browser")
        XCTAssertEqual(browser["targetInfo"]?["targetId"]?.string?.isEmpty, false)

        let named = await answers.to(
            #"{"id":2,"method":"Target.getTargetInfo","params":{"targetId":"tab"}}"#, from: client)
        XCTAssertEqual(named["targetInfo"]?["type"]?.string, "page")

        let attached = await answers.to(
            #"{"id":3,"method":"Target.attachToTarget","params":{"targetId":"tab","flatten":true}}"#, from: client)
        let session = try XCTUnwrap(attached["sessionId"]?.string)
        let own = await answers.to(
            #"{"id":4,"method":"Target.getTargetInfo","sessionId":"\#(session)"}"#, from: client)
        XCTAssertEqual(own["targetInfo"]?["targetId"]?.string, "tab")
    }
}

/// What a client is sent, by the command it answers.
@MainActor
private final class Answers {
    // MARK: - Variables

    private var waiting: CheckedContinuation<DevToolsValue, Never>?

    // MARK: - Actions - Answers

    func take(_ text: String) {
        guard let message = try? JSONDecoder().decode(DevToolsValue.self, from: Data(text.utf8)),
            let result = message["result"] ?? message["error"]
        else { return }
        waiting?.resume(returning: result)
        waiting = nil
    }

    func to(_ command: String, from client: DevToolsClient) async -> DevToolsValue {
        await withCheckedContinuation { continuation in
            waiting = continuation
            client.receive(command)
        }
    }
}

/// A browser with one tab.
private final class OneTabBrowser: DevToolsBrowsing {
    private final class Page: DevToolsPageSession {
        let deliversTrustedInput = false

        func send(method: String, parameters: DevToolsValue?, childSession: String?) async throws -> DevToolsValue {
            throw DevToolsFailure.unknownMethod(method)
        }
        func detach() {}
    }

    let product = "Crest (WebKit)"

    func userAgent() async -> String { "Crest" }
    func targets() -> [DevToolsTarget] { [DevToolsTarget(id: "tab", title: "Tab", url: "https://example.com/")] }
    func attach(
        _ id: String, events: @escaping @MainActor (DevToolsPageEvent) -> Void
    ) async -> (any DevToolsPageSession)? { Page() }
    func openTarget(url: URL, inBackground: Bool) async -> String? { nil }
    func closeTarget(_ id: String) -> Bool { false }
    func activateTarget(_ id: String) -> Bool { false }
    func releaseSessions() {}
}

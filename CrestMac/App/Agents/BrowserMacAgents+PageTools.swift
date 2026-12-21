import Foundation

/// What an agent may do with the tools a tab's page offers through WebMCP:
/// list them, and call one, which runs the page's own code in the page's
/// world. Only WebKit's pages offer them; another engine's page offers none.
/// Calls on one tab run one at a time, a tool's run among them. Automations
/// list and run tools through the same `pageTools(on:)` and `runPageTool`.
extension BrowserMacAgents {
    // MARK: - Types

    private struct PageToolCall: Decodable {
        enum CodingKeys: String, CodingKey {
            case tab, name, id, arguments
            case timeout = "timeout_ms"
        }

        let tab: UUID
        let name: String
        let id: String?
        let arguments: AgentJSON?
        let timeout: Double?
    }

    /// What a tool answered when it answered as an MCP tool result, which
    /// the agent reads as its parts.
    private struct ToolResultShape: Decodable {
        /// One part of the answer: text and images as the agent's result
        /// carries them, and any other part as its JSON, so nothing the page
        /// said is lost.
        struct Part: Decodable {
            let content: AgentToolResult.Content

            init(from decoder: any Decoder) throws {
                let part = try AgentJSON(from: decoder)
                let kind = part["type"]?.string.flatMap(AgentToolResult.Content.Kind.init(rawValue:))
                let text = part["text"]?.string
                let data = part["data"]?.string.flatMap { Data(base64Encoded: $0) != nil ? $0 : nil }
                let mimeType = part["mimeType"]?.string
                switch kind {
                case .text? where text != nil:
                    content = .text(text ?? "")
                case .image? where data != nil && mimeType != nil:
                    content = AgentToolResult.Content(type: .image, text: nil, data: data, mimeType: mimeType)
                default:
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
                    content = .text(String(decoding: try encoder.encode(part), as: UTF8.self))
                }
            }
        }

        let content: [Part]
        let isError: Bool?
    }

    // MARK: - Static Variables

    /// How long a page takes to say which tools it offers at most, which
    /// covers a page's `waitForToolsUntil()`.
    private static let listingTimeout = BrowserWebMCP.readinessTimeout + .seconds(5)
    private static let defaultToolTimeout = 60_000.0
    private static let longestToolTimeout = 120_000.0

    // MARK: - Actions - Page tools

    func listPageTools(_ call: BrowserAgentCall) async throws(BrowserAgentFailure) -> AgentToolResult {
        let reference = try call.arguments(BrowserMacAgents.TabReference.self)
        return try await serially(on: reference.tab) { () async throws(BrowserAgentFailure) -> AgentToolResult in
            let tools = try await self.pageTools(on: try await self.settledPage(for: reference.tab, call))
            guard !tools.isEmpty else {
                return .message("The page offers no tools. Use take_snapshot and act on the page instead.")
            }
            return .data(["tools": tools])
        }
    }

    func callPageTool(_ call: BrowserAgentCall) async throws(BrowserAgentFailure) -> AgentToolResult {
        let request = try call.arguments(PageToolCall.self)
        let milliseconds = request.timeout ?? Self.defaultToolTimeout
        guard (1...Self.longestToolTimeout).contains(milliseconds) else {
            throw .invalidArguments("timeout_ms must be between 1 and \(Int(Self.longestToolTimeout)).")
        }
        let arguments = request.arguments ?? .object([:])
        guard case .object = arguments else { throw .invalidArguments("arguments must be an object.") }
        let input = String(decoding: (try? JSONEncoder().encode(arguments)) ?? Data("{}".utf8), as: UTF8.self)
        return try await serially(on: request.tab) { () async throws(BrowserAgentFailure) -> AgentToolResult in
            try await self.runPageTool(
                BrowserWebMCP.ToolReference(toolId: request.id, toolName: request.name), input: input,
                on: try await self.settledPage(for: request.tab, call), timeout: .milliseconds(Int64(milliseconds)))
        }
    }

    // MARK: - Actions - Tools

    /// The tools the main frame of `page` offers once it says they are ready,
    /// each as WebMCP describes it.
    func pageTools(on page: BrowserPage) async throws(BrowserAgentFailure) -> [AgentJSON] {
        guard
            case .array(let tools) = try await evaluateTools(
                BrowserWebMCP.listing, on: page, timeout: Self.listingTimeout)
        else { return [] }
        return tools
    }

    /// Runs the tool `reference` names on `page` with `input`, a JSON object,
    /// and answers what it returned, cancelling the run when it takes longer
    /// than `timeout`.
    func runPageTool(
        _ reference: BrowserWebMCP.ToolReference, input: String, on page: BrowserPage, timeout: Duration
    ) async throws(BrowserAgentFailure) -> AgentToolResult {
        let invocationID = UUID().uuidString
        let script = """
            const started = await (async () => {
            \(BrowserWebMCP.starting(reference, input: input, invocationID: invocationID))
            })();
            if (started.status !== "Started") return started;
            return await (async () => {
            \(BrowserWebMCP.settling(invocationID))
            })();
            """
        let answer: AgentJSON
        do throws(BrowserAgentFailure) {
            answer = try await evaluateTools(script, on: page, timeout: timeout)
        } catch {
            _ = await page.enginePage.evaluate(BrowserWebMCP.cancelling(invocationID), in: .page, timeout: .seconds(5))
            throw error
        }
        guard let outcome = try? answer.decoded(as: BrowserWebMCP.Outcome.self) else {
            throw .refused("The page answered something Crest can’t read.")
        }
        return try Self.result(of: outcome, named: reference.toolName ?? outcome.toolName ?? "")
    }

    // MARK: - Actions - Results

    /// What `outcome` of tool `name`'s run says to the agent: what the tool
    /// answered, as its parts when it answered as an MCP tool result.
    private static func result(of outcome: BrowserWebMCP.Outcome, named name: String) throws(BrowserAgentFailure)
        -> AgentToolResult
    {
        switch outcome.status {
        case .completed:
            let output = outcome.output ?? ""
            // A tool's error stays one, even when it says nothing more.
            if let shaped = try? JSONDecoder().decode(ToolResultShape.self, from: Data(output.utf8)) {
                let parts = shaped.content.map(\.content)
                return AgentToolResult(
                    content: parts.isEmpty ? [.text(output)] : parts, isError: shaped.isError ?? false)
            }
            return .message(output)
        case .canceled:
            throw .refused("The page cancelled its tool \(name).")
        case .started, .error:
            if outcome.errorName == "NotFoundError" {
                throw .refused("The page has no tool \(name) now. Call list_page_tools again.")
            }
            throw .refused("The page's tool \(name) failed: \(outcome.errorText ?? outcome.errorName ?? "unknown").")
        }
    }

    // MARK: - Actions - Scripts

    /// What `script` answered in the page's world of `page`, where WebMCP
    /// lives, within `timeout`.
    private func evaluateTools(_ script: String, on page: BrowserPage, timeout: Duration)
        async throws(BrowserAgentFailure) -> AgentJSON
    {
        guard let evaluated = await page.enginePage.evaluate(script, in: .page, timeout: timeout) else {
            throw page.scriptDialog.map(BrowserAgentFailure.dialog) ?? .timedOut
        }
        if let error = evaluated.error { throw .refused("The page’s tools couldn’t be reached: \(error)") }
        guard let json = evaluated.json, let value = try? JSONDecoder().decode(AgentJSON.self, from: Data(json.utf8))
        else { return .null }
        return value
    }
}

import Foundation

/// What automations the person makes, such as shortcuts, may do with the
/// tools a tab's page offers through WebMCP: list them, and run one. They
/// reach the tabs the core's `AutomationTabs` answers, whether or not agents
/// are on, and run a tool unasked only when `AutomationToolConsent` says so;
/// otherwise the person is asked once for that tool on that site. Their runs
/// share each tab's line with agents' calls, so the two never interleave.
extension BrowserMacAgents {
    // MARK: - Types

    /// A tool a tab's page offers, as WebMCP describes it: the registration
    /// it runs, its name and what it says it does, the arguments it takes as
    /// JSON Schema, and whether it says it only reads.
    struct AutomationPageTool: Decodable, Sendable {
        private enum CodingKeys: String, CodingKey {
            case toolID = "toolId"
            case name, title, description, inputSchema, annotations
        }

        private struct Annotations: Decodable {
            let readOnlyHint: Bool?
        }

        let toolID: String?
        let name: String
        let title: String?
        let description: String
        let inputSchema: String?
        let isReadOnly: Bool

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            toolID = try container.decodeIfPresent(String.self, forKey: .toolID)
            name = try container.decode(String.self, forKey: .name)
            title = try container.decodeIfPresent(String.self, forKey: .title)
            description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
            let schema = try container.decodeIfPresent(AgentJSON.self, forKey: .inputSchema)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            inputSchema = try schema.map { String(decoding: try encoder.encode($0), as: UTF8.self) }
            isReadOnly = try container.decodeIfPresent(Annotations.self, forKey: .annotations)?.readOnlyHint ?? false
        }
    }

    /// A tool an automation is about to run, and whether the person must be
    /// asked first.
    private struct AutomationPlan: Sendable {
        let tool: AutomationPageTool
        let access: AutomationToolAccess
    }

    // MARK: - Static Variables

    /// How long a tool runs for an automation at most before Crest cancels
    /// the run.
    static let automationToolTimeout = Duration.seconds(60)

    // MARK: - Actions - Automations

    /// The tabs automations may use now, in the session's order.
    func automationTabs() throws(BrowserAgentFailure) -> [AutomationTab] {
        do {
            return try core.query(AutomationTabs()).tabs
        } catch {
            throw .rejected(error)
        }
    }

    /// The tools the page of tab `tabID` offers, which loads for the asking
    /// when it isn't loaded.
    func automationTools(in tabID: UUID) async throws(BrowserAgentFailure) -> [AutomationPageTool] {
        try await serially(on: tabID) { () async throws(BrowserAgentFailure) -> [AutomationPageTool] in
            try await self.withAutomationPage(tabID) { page async throws(BrowserAgentFailure) in
                try await self.automationTools(on: page)
            }
        }
    }

    /// Runs the tool `name` the page of tab `tabID` offers with `arguments`,
    /// a JSON object, and answers what it returned. When the core says the
    /// person must be asked first, `consent` asks them, and their yes is kept
    /// for that tool on that site; meanwhile the tab's other work goes on.
    func runAutomationTool(
        named name: String, in tabID: UUID, arguments: String,
        consent: @MainActor (AutomationPageTool, SiteOrigin) async -> Bool
    ) async throws(BrowserAgentFailure) -> AgentToolResult {
        let input = try Self.automationInput(arguments)
        let plan = try await serially(on: tabID) { () async throws(BrowserAgentFailure) -> AutomationPlan in
            try await self.withAutomationPage(tabID) { page async throws(BrowserAgentFailure) in
                try await self.plan(name, in: tabID, on: page)
            }
        }
        if plan.access.asksFirst {
            guard await consent(plan.tool, plan.access.tool.origin) else {
                throw BrowserAgentFailure(String(localized: "You didn’t allow this shortcut to use \(name)."))
            }
            do {
                _ = try core.send(AllowAutomationTool(tool: plan.access.tool))
            } catch {
                throw .rejected(error)
            }
        }
        return try await serially(on: tabID) { () async throws(BrowserAgentFailure) -> AgentToolResult in
            try await self.withAutomationPage(tabID) { page async throws(BrowserAgentFailure) in
                // The page may have moved on while the person was asked, so
                // what runs is what it offers now, and must still be allowed.
                let current = try await self.plan(name, in: tabID, on: page)
                guard !current.access.asksFirst else {
                    throw BrowserAgentFailure(String(localized: "The page changed before \(name) could run."))
                }
                return try await self.runPageTool(
                    BrowserWebMCP.ToolReference(toolId: current.tool.toolID, toolName: name), input: input, on: page,
                    timeout: Self.automationToolTimeout)
            }
        }
    }

    // MARK: - Actions - Pages

    /// The tool `name` of `page`, the page of tab `tabID`, and whether the
    /// person must be asked before an automation runs it there.
    private func plan(_ name: String, in tabID: UUID, on page: BrowserPage) async throws(BrowserAgentFailure)
        -> AutomationPlan
    {
        guard let tool = try await automationTools(on: page).first(where: { $0.name == name }) else {
            throw BrowserAgentFailure(String(localized: "The page doesn’t offer \(name) now."))
        }
        guard let address = page.live.url else { throw .notWebPage }
        do {
            let access = try core.query(
                AutomationToolConsent(tabID: tabID, address: address, toolName: name, isReadOnly: tool.isReadOnly))
            return AutomationPlan(tool: tool, access: access)
        } catch {
            throw .rejected(error)
        }
    }

    private func automationTools(on page: BrowserPage) async throws(BrowserAgentFailure) -> [AutomationPageTool] {
        try await pageTools(on: page).compactMap { try? $0.decoded(as: AutomationPageTool.self) }
    }

    /// Runs `work` on the page of tab `tabID` once it settled, which loads
    /// when it isn't loaded and renders while no window shows it.
    private func withAutomationPage<Value>(
        _ tabID: UUID, _ work: (BrowserPage) async throws(BrowserAgentFailure) -> Value
    ) async throws(BrowserAgentFailure) -> Value {
        guard let reached = try automationTabs().first(where: { $0.tabID == tabID }),
            let space = core.state.workspaces.values.lazy.filter(\.kind.keepsAppPreferences)
                .compactMap({ $0.spaces.model(reached.spaceID) }).first,
            let tab = space.tabs.model(tabID)
        else {
            throw .rejected(.automationTabUnavailable(AutomationTabUnavailable(tabID: tabID)))
        }
        guard let page = application.pages.agentPage(for: tab, in: space) else { throw .noPage }
        await settle(page)
        guard Self.showsWebPage(page.live.url) else { throw .notWebPage }
        let pageID = page.enginePage.id
        let size =
            frontWindow(over: space)?.pages.presentationWindow?.contentLayoutRect.size
            ?? CGSize(width: 1280, height: 800)
        let renders =
            !automationRenders.contains(tabID) && !agentsRender(tabID, page: pageID)
            && page.enginePage.holdRendering(true, size: size)
        if renders {
            automationRenders.insert(tabID)
            // A page that took a size lays out again before it is read.
            try? await Task.sleep(for: .milliseconds(150))
        }
        defer {
            if renders {
                automationRenders.remove(tabID)
                if !agentsRender(tabID, page: pageID), page.enginePage.id == pageID {
                    page.enginePage.holdRendering(false, size: .zero)
                }
            }
        }
        return try await work(page)
    }

    // MARK: - Actions - Arguments

    /// `arguments` as the JSON object a tool takes: none is an empty one.
    private static func automationInput(_ arguments: String) throws(BrowserAgentFailure) -> String {
        let trimmed = arguments.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "{}" }
        guard let value = try? JSONDecoder().decode(AgentJSON.self, from: Data(trimmed.utf8)), case .object = value
        else {
            throw BrowserAgentFailure(String(localized: "The arguments must be a JSON object."))
        }
        return trimmed
    }
}

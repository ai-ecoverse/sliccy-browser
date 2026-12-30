import Foundation

/// Crest's own commands, as an agent runs them on a tab it uses. The core says
/// which ones an agent may run, which ask the person first and why one can't
/// run, and runs them as it runs a key or a menu's row, so nothing here is
/// named for one command and a new one needs nothing here.
extension BrowserMacAgents {
    // MARK: - Types

    private struct CommandUse: Decodable {
        let tab: UUID
        let command: String
    }

    private struct CommandListing: Encodable {
        let name: String
        let title: String
        let summary: String?
        let asksPerson: Bool
        /// Why it would do nothing now, or nil while it can run.
        let unavailable: String?

        init(_ offered: AgentCommand) {
            name = offered.command.name
            title = String(localized: offered.command.title)
            summary = offered.command.summary.map { String(localized: $0) }
            asksPerson = offered.asksPerson
            unavailable = offered.obstacle?.explanation
        }
    }

    // MARK: - Actions - Commands

    func listCommands(_ call: BrowserAgentCall) async throws(BrowserAgentFailure) -> AgentToolResult {
        let reference = try call.arguments(TabReference.self)
        return try await serially(on: reference.tab) { () async throws(BrowserAgentFailure) -> AgentToolResult in
            let page = try await self.settledPage(for: reference.tab, call)
            return .data(["commands": try self.offers(on: reference.tab, page: page, call).map(CommandListing.init)])
        }
    }

    /// Runs the command an agent names, once the person agreed when it asks.
    func runCommand(_ call: BrowserAgentCall) async throws(BrowserAgentFailure) -> AgentToolResult {
        let use = try call.arguments(CommandUse.self)
        let page = try await settledPage(for: use.tab, call)
        guard let offered = try offers(on: use.tab, page: page, call).first(where: { $0.command.name == use.command })
        else { throw .unknownCommand(use.command) }
        if let obstacle = offered.obstacle { throw .rejected(obstacle) }
        if offered.asksPerson { try await approve(offered.command, on: use.tab, call) }
        return try await serially(on: use.tab) { () async throws(BrowserAgentFailure) -> AgentToolResult in
            // The person may have moved the tab on while asked.
            let page = try await self.settledPage(for: use.tab, call)
            try self.perform(offered.command, on: use.tab, page: page, agreed: offered.asksPerson, call)
            let title = String(localized: offered.command.title)
            self.note(.ranCommand, title, call)
            return .message("Crest ran \(title). list_tabs shows how the tabs stand now.")
        }
    }

    /// Runs `command` on tab `tabID`, whose page is `page`. `agreed` says the
    /// person was asked and agreed. Throws why the core refused it.
    func perform(
        _ command: BrowserCommand, on tabID: UUID, page: BrowserPage, agreed: Bool, _ call: BrowserAgentCall
    ) throws(BrowserAgentFailure) {
        let (space, _) = try claim(tabID, call)
        let browser = commandBrowser(over: space)
        let running = PerformAgentCommand(
            sessionID: call.sessionID, tabID: tabID, command: command, context: context(of: page, in: browser),
            personAgreed: agreed)
        do {
            try browser.commitCopying(running, in: space)
        } catch {
            throw .rejected(error)
        }
    }

    /// The commands the agent may run on tab `tabID`, whose page is `page`.
    private func offers(on tabID: UUID, page: BrowserPage, _ call: BrowserAgentCall) throws(BrowserAgentFailure)
        -> [AgentCommand]
    {
        let (space, _) = try claim(tabID, call)
        do {
            return try core.query(
                AgentCommands(
                    sessionID: call.sessionID, tabID: tabID,
                    context: context(of: page, in: commandBrowser(over: space))))
        } catch {
            throw .rejected(error)
        }
    }

    private func approve(_ command: BrowserCommand, on tabID: UUID, _ call: BrowserAgentCall)
        async throws(BrowserAgentFailure)
    {
        let session = try connectedSession(call)
        let reached = try reach(call).spaces.lazy.compactMap { space in
            space.tabs.first { $0.tabID == tabID }.map { (space.name, $0.title) }
        }.first
        guard let (spaceName, tabTitle) = reached else {
            throw .rejected(.agentTabUnavailable(AgentTabUnavailable(tabID: tabID)))
        }
        try await approvals.approve(
            BrowserAgentCommandUse(
                agentName: try allowedName(of: session), command: command, tabTitle: tabTitle, spaceName: spaceName),
            for: ObjectIdentifier(call.link))
    }

    // MARK: - Actions - Places

    /// The store of the window that hears a command on a tab of `space`: the
    /// front one over it, or the application's with none open.
    private func commandBrowser(over space: SpaceModel) -> BrowserStore {
        frontWindow(over: space)?.browser ?? application.browser
    }

    /// Where a command on `page` runs, as `browser` hears it. The page first
    /// tells the core of its history, which Back and Forward step through.
    private func context(of page: BrowserPage, in browser: BrowserStore) -> CommandContext {
        page.refreshNavigationState()
        return CommandContext(
            windowID: browser.windowID, pageID: page.corePage.id,
            layoutDirection: CrestPlatformLayout.readsRightToLeft ? .rightToLeft : .leftToRight, fromKeys: false)
    }
}

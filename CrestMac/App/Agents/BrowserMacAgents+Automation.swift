import Foundation

/// The pages automations, such as shortcuts, reach on the Mac: a tab's page,
/// which loads for the asking without a window showing it and renders while
/// the work on it lasts. Their work shares each tab's line with agents'
/// calls, so the two never interleave, and lets a page that an agent keeps
/// rendering go on rendering.
extension BrowserMacAgents: BrowserAutomationPages {
    // MARK: - Types

    /// A tab's page as an automation reads it: scripts run in the page's own
    /// world, where WebMCP lives.
    private struct AutomationPage: BrowserAutomationPage {
        let page: BrowserPage

        var address: String? { page.live.url }

        func evaluate(_ body: String, timeout: Duration) async throws -> Data {
            guard let evaluated = await page.enginePage.evaluate(body, in: .page, timeout: timeout) else {
                throw BrowserAutomationFailure.timedOut
            }
            if let error = evaluated.error { throw BrowserAutomationFailure(error) }
            return Data((evaluated.json ?? "null").utf8)
        }
    }

    // MARK: - Actions - Automations

    func withPage<Value: Sendable>(
        _ tabID: UUID, _ work: @escaping @MainActor (any BrowserAutomationPage) async throws -> Value
    ) async throws -> Value {
        do {
            return try await serially(on: tabID) { () async throws(BrowserAgentFailure) -> Value in
                try await self.withAutomationPage(tabID) { page async throws(BrowserAgentFailure) in
                    do {
                        return try await work(AutomationPage(page: page))
                    } catch {
                        throw BrowserAgentFailure(error.localizedDescription)
                    }
                }
            }
        } catch {
            throw BrowserAutomationFailure(error.message)
        }
    }

    // MARK: - Actions - Pages

    /// Runs `work` on the page of tab `tabID` once it settled, which loads
    /// when it isn't loaded and renders while no window shows it.
    private func withAutomationPage<Value>(
        _ tabID: UUID, _ work: (BrowserPage) async throws(BrowserAgentFailure) -> Value
    ) async throws(BrowserAgentFailure) -> Value {
        let reached: AutomationTab?
        do {
            reached = try core.query(AutomationTabs()).tabs.first { $0.tabID == tabID }
        } catch {
            throw .rejected(error)
        }
        guard let reached,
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
        // The run owns the page's rendering while it lasts, even when an
        // agent held it first, so the agent letting go leaves it rendering.
        // Runs on one tab come one at a time, so one owns it at most.
        let isHeld = agentsRender(tabID, page: pageID)
        automationRenders[tabID] = pageID
        if !isHeld {
            let size =
                frontWindow(over: space)?.pages.presentationWindow?.contentLayoutRect.size
                ?? CGSize(width: 1280, height: 800)
            if page.enginePage.holdRendering(true, size: size) {
                // A page that took a size lays out again before it is read.
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        defer {
            automationRenders[tabID] = nil
            // The page rests once neither the run nor an agent uses it,
            // including when the agent that held it let go during the run.
            if !agentsRender(tabID, page: pageID), page.enginePage.id == pageID {
                page.enginePage.holdRendering(false, size: .zero)
            }
        }
        return try await work(page)
    }
}

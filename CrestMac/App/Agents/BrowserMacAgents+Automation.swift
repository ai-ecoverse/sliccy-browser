import AppKit

/// The pages and windows automations, such as shortcuts, reach on the Mac: a
/// tab's page, which loads for the asking without a window showing it and
/// renders while the work on it lasts, and the browser window in front,
/// which shows what they ask. Their work shares each tab's line with agents'
/// calls, so the two never interleave, and lets a page that an agent keeps
/// rendering go on rendering.
extension BrowserMacAgents: BrowserAutomationWindows {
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

        func read(_ body: String, timeout: Duration) async throws -> Data {
            guard let evaluated = await page.enginePage.evaluate(body, in: .agent, timeout: timeout) else {
                throw BrowserAutomationFailure.timedOut
            }
            if let error = evaluated.error { throw BrowserAutomationFailure(error) }
            return Data((evaluated.json ?? "null").utf8)
        }
    }

    // MARK: - Variables

    var shownSpaceID: UUID? { frontBrowserWindow?.browser.shownSpace?.id }
    var shownTabID: UUID? { frontBrowserWindow?.browser.shownTab?.id }
    var showsPrivateBrowsing: Bool { application.stackedWindowIDs.first == application.privatePages.windowID }

    /// The browser window in front when it is one of the person's own
    /// session; nil while the private window or a temporary one is in
    /// front, or none is open.
    private var frontBrowserWindow: BrowserMacWindowModel? {
        Self.frontmost(
            of: application.stackedWindowIDs, privateWindowID: application.privatePages.windowID,
            window: { self.application.windowCoordinator.existingModel(for: $0) }, isTemporary: \.isTemporary)
    }

    /// Of the windows `stacked` names, frontmost first, the one in front as
    /// `window` answers it, unless it is the private window
    /// `privateWindowID` or a temporary one: a shortcut reads what the person
    /// looks at, never a window behind it.
    static func frontmost<Window>(
        of stacked: [UUID], privateWindowID: UUID, window: (UUID) -> Window?, isTemporary: (Window) -> Bool
    ) -> Window? {
        guard let front = stacked.first, front != privateWindowID, let shown = window(front), !isTemporary(shown)
        else { return nil }
        return shown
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

    // MARK: - Actions - Windows

    /// The Mac opens a browser window for what a shortcut asks when none is
    /// open, so it never waits for one.
    func awaitWindow() async {}

    func onNextWindow(_ work: @escaping @MainActor () async -> Void) async {
        await work()
    }

    func openTab(_ url: URL, in spaceID: UUID, shows: Bool) throws -> UUID {
        let space = try ownSpace(spaceID)
        guard
            let tabID = (frontWindow(over: space)?.browser ?? application.browser).openNewTab(
                url: url, in: space.id, selecting: false)
        else { throw BrowserAutomationFailure.noPage }
        if shows { try showTab(tabID, in: space.id) }
        return tabID
    }

    func showTab(_ tabID: UUID, in spaceID: UUID) throws {
        let window = try windowShowing(try ownSpace(spaceID))
        guard window.browser.activateSessionTab(tabID, in: spaceID) else { throw BrowserAutomationFailure.noPage }
        bringForward(window)
    }

    func closeTab(_ tabID: UUID, in spaceID: UUID) async -> Bool {
        guard let space = try? ownSpace(spaceID) else { return false }
        if (frontWindow(over: space)?.browser ?? application.browser).closeTab(tabID, in: space.id) { return true }
        // A page asked whether it may go answers after this returns.
        let deadline = ContinuousClock.now + .seconds(2)
        while space.tabs.contains(tabID), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return !space.tabs.contains(tabID)
    }

    func showSpace(_ spaceID: UUID) throws {
        let window = try windowShowing(try ownSpace(spaceID))
        bringForward(window)
    }

    func openPrivateWindow(at url: URL?) throws {
        if let url {
            windows.openInPrivateWindow(url)
        } else {
            windows.openPrivateWindow()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func openQuickWindow(_ url: URL, in spaceID: UUID) throws {
        let space = try ownSpace(spaceID)
        let request = BrowserQuickWindowRequest(
            url: url, spaceAssignment: BrowserSpaceRuntimeAssignment(spaceID: space.id, profileID: space.profileID))
        guard let windowID = windows.openQuickWindow(request), windows.quickWindow(windowID) != nil else {
            throw BrowserAutomationFailure.noWindow
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func openPeek(_ url: URL, over tabID: UUID, in spaceID: UUID) throws {
        let space = try ownSpace(spaceID)
        guard let window = frontBrowserWindow, window.browser.shownTab?.id == tabID, let tab = space.shownTab(tabID)
        else { throw BrowserAutomationFailure.noShownTab }
        window.pages.presentPeek(
            BrowserPeekRequest(
                url: url, sourceTabID: tabID, sourceTitle: tab.title,
                spaceAssignment: BrowserSpaceRuntimeAssignment(space: space), trigger: .shortcut))
        bringForward(window)
    }

    /// Space `spaceID` of the person's own session.
    private func ownSpace(_ spaceID: UUID) throws -> SpaceModel {
        guard
            let space = core.state.workspaces.values.lazy.filter(\.kind.keepsAppPreferences)
                .compactMap({ $0.spaces.model(spaceID) }).first
        else { throw BrowserAutomationFailure.spaceUnavailable }
        return space
    }

    /// The browser window in front that shows `space`: the front window over
    /// its workspace, or a new one when none is open, which shows `space`.
    private func windowShowing(_ space: SpaceModel) throws -> BrowserMacWindowModel {
        guard let window = frontWindow(over: space) else {
            do {
                return try openWindow(over: space)
            } catch {
                throw BrowserAutomationFailure.noWindow
            }
        }
        window.browser.selectSpace(space.id)
        return window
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
            let size = application.renderingSize(over: space)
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

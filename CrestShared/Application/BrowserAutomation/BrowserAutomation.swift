import Foundation

/// Where Crest's App Intents, which shortcuts and Siri run, reach the running
/// app, and what they may do there with the tools a tab's page offers
/// through WebMCP: list them, and run one. They reach the tabs the core's
/// `AutomationTabs` answers, and run a tool unasked only when
/// `AutomationToolConsent` says so; otherwise the person is asked once for
/// that tool on that site, and the core keeps their yes.
///
/// An intent that arrives while Crest still launches, as when it launched
/// for that intent, waits for the platform's pages a while.
@MainActor
final class BrowserAutomation {
    // MARK: - Types

    /// A tool an automation is about to run, and whether the person must be
    /// asked first.
    private struct Plan: Sendable {
        let tool: BrowserPageTool
        let access: AutomationToolAccess
    }

    /// What a tool answered when it answered as an MCP tool result.
    private struct ToolResult: Decodable {
        let content: [DevToolsValue]
        let isError: Bool?
    }

    // MARK: - Static Variables

    private static let launchTimeout = Duration.seconds(30)
    /// How long a page takes to say which tools it offers at most, which
    /// covers a page's `waitForToolsUntil()`.
    private static let listingTimeout = BrowserWebMCP.readinessTimeout + .seconds(5)
    /// How long a tool runs at most before Crest cancels the run.
    private static let toolTimeout = Duration.seconds(60)
    /// The most of a page's text a shortcut reads.
    private static let textLimit = 100_000
    private static let unfocusedSpaceKey = ProductContainer.setting("automation.unfocusedSpace")
    /// What `unfocused` keeps while private browsing was in front.
    private static let privateBrowsing = "private"

    // MARK: - Variables

    private var running: (any BrowserAutomationWindows)?
    private var isStopped = false
    private var waiting: [UUID: CheckedContinuation<(any BrowserAutomationWindows)?, Never>] = [:]
    /// What the window in front showed before a Focus showed a Space: the
    /// Space's identity, or `privateBrowsing`, which it shows again once the
    /// Focus ends, even after Crest relaunched in between. It stays on this
    /// device.
    private var unfocused: String? {
        get { defaults.string(forKey: Self.unfocusedSpaceKey) }
        set { defaults.set(newValue, forKey: Self.unfocusedSpaceKey) }
    }
    /// The latest change of Focus, which one still waiting for a window
    /// applies only while it stays the latest.
    private var focusRequest: UUID?
    private let defaults: UserDefaults

    // MARK: - Initializers

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Actions - Lifecycle

    /// Hands intents `pages` from now on, and to every intent waiting.
    func run(_ pages: any BrowserAutomationWindows) {
        guard !isStopped else { return }
        running = pages
        resumeWaiting(with: pages)
    }

    /// Hands intents nothing more, as Crest quits.
    func stop() {
        isStopped = true
        running = nil
        resumeWaiting(with: nil)
    }

    // MARK: - Actions - Tabs

    /// The core, once Crest has launched.
    func core() async throws -> CrestCore {
        try await pages().core
    }

    /// The tabs automations may use now, in the session's order.
    func tabs() async throws -> [AutomationTab] {
        let core = try await core()
        do {
            return try core.query(AutomationTabs()).tabs
        } catch {
            throw BrowserAutomationFailure.rejected(error)
        }
    }

    /// The tab the window in front shows, when it is one automations may use.
    func shownTab() async throws -> AutomationTab {
        let windows = try await pages()
        await windows.awaitWindow()
        guard let tabID = windows.shownTabID, let tab = try await tabs().first(where: { $0.tabID == tabID }) else {
            throw BrowserAutomationFailure.noShownTab
        }
        return tab
    }

    /// The tabs automations may use that sit in Space `spaceID` when given,
    /// are pinned when `pinnedOnly`, and show `text` in their title or
    /// address when given, in the session's order.
    func findTabs(in spaceID: UUID?, pinnedOnly: Bool, containing text: String?) async throws -> [AutomationTab] {
        let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return try await tabs().filter { tab in
            (spaceID.map { tab.spaceID == $0 } ?? true) && (!pinnedOnly || tab.placement == .pinned)
                && (text.isEmpty || [tab.title, tab.url ?? ""].contains { $0.localizedStandardContains(text) })
        }
    }

    /// Opens `url` as a new tab of Space `spaceID`, or of the Space in front
    /// without one, shown in front when `shows`, and answers the tab.
    func openTab(_ url: URL, in spaceID: UUID?, shows: Bool) async throws -> AutomationTab {
        let windows = try await pages()
        await windows.awaitWindow()
        guard ExternalWebLink.accepts(url) else { throw BrowserAutomationFailure.unsupportedAddress }
        let space = try await openableSpace(spaceID ?? windows.shownSpaceID)
        let tabID = try windows.openTab(url, in: space.spaceID, shows: shows)
        guard let tab = try await tabs().first(where: { $0.tabID == tabID }) else {
            throw BrowserAutomationFailure.noPage
        }
        return tab
    }

    /// Shows tab `tabID` in front.
    func showTab(_ tabID: UUID) async throws {
        let windows = try await pages()
        await windows.awaitWindow()
        let tab = try await usableTab(tabID)
        try windows.showTab(tab.tabID, in: tab.spaceID)
    }

    /// Closes tab `tabID`, an open tab, never a pinned or saved one, which
    /// stay the person's.
    func closeTab(_ tabID: UUID) async throws {
        let windows = try await pages()
        let tab = try await usableTab(tabID)
        guard tab.placement == .current else { throw BrowserAutomationFailure.pinnedOrSaved }
        guard await windows.closeTab(tab.tabID, in: tab.spaceID) else { throw BrowserAutomationFailure.stillOpen }
    }

    // MARK: - Actions - Spaces

    /// The Spaces of the person's own session automations may show.
    func spaces() async throws -> [AutomationSpace] {
        let core = try await core()
        do {
            return try core.query(AutomationSpaces()).spaces
        } catch {
            throw BrowserAutomationFailure.rejected(error)
        }
    }

    /// Shows Space `spaceID` in front, which asks the person to unlock it
    /// when it is locked, as showing it any other way does.
    func showSpace(_ spaceID: UUID) async throws {
        let windows = try await pages()
        await windows.awaitWindow()
        guard try await spaces().contains(where: { $0.spaceID == spaceID }) else {
            throw BrowserAutomationFailure.spaceUnavailable
        }
        try windows.showSpace(spaceID)
    }

    /// Shows Space `spaceID` in front as a Focus starts, or, with none as it
    /// ends, the Space the window showed before.
    /// A Focus that starts or ends while no window is up applies once one
    /// comes up, unless a later change of Focus replaced it meanwhile.
    func focus(on spaceID: UUID?) async throws {
        let windows = try await pages()
        let request = UUID()
        focusRequest = request
        await windows.onNextWindow { [weak self] in
            guard let self, self.focusRequest == request else { return }
            await self.applyFocus(spaceID, in: windows)
        }
    }

    private func applyFocus(_ spaceID: UUID?, in windows: any BrowserAutomationWindows) async {
        guard let spaceID else {
            // What the window showed before: a Space, or private browsing.
            switch unfocused {
            case Self.privateBrowsing?: try? windows.openPrivateWindow(at: nil)
            case let shown?: if let shownID = UUID(uuidString: shown) { try? await showSpace(shownID) }
            case nil: break
            }
            unfocused = nil
            return
        }
        if unfocused == nil {
            unfocused = windows.showsPrivateBrowsing ? Self.privateBrowsing : windows.shownSpaceID?.uuidString
        }
        try? await showSpace(spaceID)
    }

    // MARK: - Actions - Windows

    /// Opens private browsing in front, at `url` when one is given.
    func openPrivateWindow(at url: URL?) async throws {
        let windows = try await pages()
        await windows.awaitWindow()
        if let url, !ExternalWebLink.accepts(url) { throw BrowserAutomationFailure.unsupportedAddress }
        try windows.openPrivateWindow(at: url)
    }

    /// Opens `url` in a Quick Window of Space `spaceID`, or of the Space in
    /// front without one.
    func openQuickWindow(_ url: URL, in spaceID: UUID?) async throws {
        let windows = try await pages()
        await windows.awaitWindow()
        guard ExternalWebLink.accepts(url) else { throw BrowserAutomationFailure.unsupportedAddress }
        let space = try await openableSpace(spaceID ?? windows.shownSpaceID)
        try windows.openQuickWindow(url, in: space.spaceID)
    }

    /// Opens `url` in Peek over the tab the window in front shows.
    func openPeek(_ url: URL) async throws {
        let windows = try await pages()
        await windows.awaitWindow()
        guard ExternalWebLink.accepts(url) else { throw BrowserAutomationFailure.unsupportedAddress }
        let tab = try await shownTab()
        try windows.openPeek(url, over: tab.tabID, in: tab.spaceID)
    }

    // MARK: - Actions - Links

    /// `url` as Super Copy leaves it, without the trackers and redirects the
    /// core removes.
    func cleanLink(_ url: URL) async throws -> URL {
        guard let cleaned = try await core().linkToCopy(url).url else { throw BrowserAutomationFailure.uncleanable }
        return cleaned
    }

    // MARK: - Actions - Reading

    /// The readable text of the page of tab `tabID` as Markdown, read in a
    /// world of Crest's own, which loads the page when it isn't loaded.
    /// Every link's destination leaves Crest as Super Copy cleans it, and a
    /// destination Super Copy can't clean leaves as nothing.
    func pageText(in tabID: UUID) async throws -> String {
        let pages = try await pages()
        let core = pages.core
        // A token no page can guess, so text a page writes is never taken
        // for a link.
        let token = "crest-link-\(UUID().uuidString.lowercased())-"
        return try await onPage(tabID, of: pages) { page in
            let read = try await page.read(
                BrowserPageTextScript.markdown(limit: Self.textLimit, linkToken: token), timeout: .seconds(15))
            let answer = try? JSONDecoder().decode(DevToolsValue.self, from: read)
            guard case .string(let text)? = answer?["text"] else { throw BrowserAutomationFailure.unreadable }
            guard case .array(let links)? = answer?["links"] else { return text }
            var cleaned = text
            // The highest numbers first, so a token never matches the start
            // of a longer one.
            for (index, link) in links.enumerated().reversed() {
                let address: String =
                    if case .string(let href) = link, let url = URL(string: href),
                        let copied = core.linkToCopy(url).url
                    {
                        copied.absoluteString
                    } else {
                        ""
                    }
                cleaned = cleaned.replacingOccurrences(of: "\(token)\(index)", with: address)
            }
            return cleaned
        }
    }

    // MARK: - Actions - Reach

    /// The tab `tabID`, when it is one automations may use.
    private func usableTab(_ tabID: UUID) async throws -> AutomationTab {
        guard let tab = try await tabs().first(where: { $0.tabID == tabID }) else {
            throw BrowserAutomationFailure.rejected(.automationTabUnavailable(AutomationTabUnavailable(tabID: tabID)))
        }
        return tab
    }

    /// The Space `spaceID` names, or the first unlocked one without it, when
    /// automations may open something in it: one of the person's own Spaces
    /// that isn't locked.
    private func openableSpace(_ spaceID: UUID?) async throws -> AutomationSpace {
        let spaces = try await spaces()
        let named: AutomationSpace? =
            if let spaceID { spaces.first { $0.spaceID == spaceID } } else { spaces.first { !$0.isLocked } }
        guard let space = named else { throw BrowserAutomationFailure.spaceUnavailable }
        guard !space.isLocked else { throw BrowserAutomationFailure.spaceLocked(space.name) }
        return space
    }

    // MARK: - Actions - Tools

    /// The tools the page of tab `tabID` offers, which loads when it isn't
    /// loaded.
    func tools(in tabID: UUID) async throws -> [BrowserPageTool] {
        try await onPage(tabID, of: try await pages()) { page in try await Self.tools(on: page) }
    }

    /// Runs the tool `name` the page of tab `tabID` offers with `arguments`,
    /// a JSON object, and answers what it returned as text. When the core
    /// says the person must be asked first, `consent` asks them, and their yes
    /// is kept for that tool on that site; meanwhile the tab's other work goes
    /// on, and the tool runs only if the page still offers it on that site.
    func runTool(
        named name: String, in tabID: UUID, arguments: String,
        consent: @MainActor (BrowserPageTool, SiteOrigin) async -> Bool
    ) async throws -> String {
        let input = try Self.input(arguments)
        let pages = try await pages()
        let core = pages.core
        let plan = try await onPage(tabID, of: pages) { page in
            try await Self.plan(name, in: tabID, on: page, core: core)
        }
        if plan.access.asksFirst {
            guard await consent(plan.tool, plan.access.tool.origin) else {
                throw BrowserAutomationFailure.declined(name)
            }
            do {
                _ = try core.send(AllowAutomationTool(tool: plan.access.tool))
            } catch {
                throw BrowserAutomationFailure.rejected(error)
            }
        }
        return try await onPage(tabID, of: pages) { page in
            // The tool runs only where the person was asked about it, or
            // where it ran unasked: a page that moved to another site, even
            // one whose tool of that name runs unasked, runs nothing.
            let current = try await Self.plan(name, in: tabID, on: page, core: core)
            guard !current.access.asksFirst, current.access.tool == plan.access.tool else {
                throw BrowserAutomationFailure.changed(name)
            }
            return try await Self.run(current.tool, input: input, on: page)
        }
    }

    /// Runs `work` on the page of tab `tabID`, which the core keeps loaded,
    /// through memory pressure and cleanup alike, until `work` ends.
    private func onPage<Value: Sendable>(
        _ tabID: UUID, of pages: any BrowserAutomationPages,
        _ work: @escaping @MainActor (any BrowserAutomationPage) async throws -> Value
    ) async throws -> Value {
        do {
            _ = try pages.core.send(HoldAutomationTab(tabID: tabID, held: true))
        } catch {
            throw BrowserAutomationFailure.rejected(error)
        }
        defer { _ = try? pages.core.send(HoldAutomationTab(tabID: tabID, held: false)) }
        return try await pages.withPage(tabID, work)
    }

    // MARK: - Actions - Pages

    /// The tool `name` of `page`, the page of tab `tabID`, and whether the
    /// person must be asked before an automation runs it there.
    private static func plan(_ name: String, in tabID: UUID, on page: any BrowserAutomationPage, core: CrestCore)
        async throws -> Plan
    {
        guard let tool = try await tools(on: page).first(where: { $0.name == name }) else {
            throw BrowserAutomationFailure.missing(name)
        }
        guard let address = page.address else { throw BrowserAutomationFailure.notWebPage }
        do {
            let access = try core.query(
                AutomationToolConsent(tabID: tabID, address: address, toolName: name, isReadOnly: tool.isReadOnly))
            return Plan(tool: tool, access: access)
        } catch {
            throw BrowserAutomationFailure.rejected(error)
        }
    }

    private static func tools(on page: any BrowserAutomationPage) async throws -> [BrowserPageTool] {
        let listed = try await page.evaluate(BrowserWebMCP.listing, timeout: listingTimeout)
        guard case .array(let tools) = try? JSONDecoder().decode(DevToolsValue.self, from: listed) else { return [] }
        return tools.compactMap { try? $0.decoded(as: BrowserPageTool.self) }
    }

    /// Runs `tool` on `page` with `input`, and answers what it returned,
    /// cancelling the run when it takes longer than `toolTimeout`.
    private static func run(_ tool: BrowserPageTool, input: String, on page: any BrowserAutomationPage)
        async throws -> String
    {
        let invocationID = UUID().uuidString
        let answer: Data
        do {
            answer = try await page.evaluate(
                BrowserWebMCP.running(
                    BrowserWebMCP.ToolReference(toolId: tool.toolID, toolName: tool.name), input: input,
                    invocationID: invocationID),
                timeout: toolTimeout)
        } catch {
            _ = try? await page.evaluate(BrowserWebMCP.cancelling(invocationID), timeout: .seconds(5))
            throw error
        }
        guard let outcome = try? JSONDecoder().decode(BrowserWebMCP.Outcome.self, from: answer) else {
            throw BrowserAutomationFailure.unreadable
        }
        switch outcome.status {
        case .completed:
            return try text(of: outcome.output ?? "", named: tool.name)
        case .canceled:
            throw BrowserAutomationFailure.canceled(tool.name)
        case .started, .error:
            if outcome.errorName == "NotFoundError" { throw BrowserAutomationFailure.missing(tool.name) }
            throw BrowserAutomationFailure.failed(
                tool.name, outcome.errorText ?? outcome.errorName ?? String(localized: "unknown"))
        }
    }

    /// What a tool answered as text: an MCP tool result's text parts, each
    /// other part as its JSON, and anything else as the page said it. A tool
    /// result that is an error stays one.
    private static func text(of output: String, named name: String) throws -> String {
        guard let result = try? JSONDecoder().decode(ToolResult.self, from: Data(output.utf8)) else { return output }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let parts = result.content.map { part in
            if case .string(let text)? = part["text"], part["type"] == .string("text") { return text }
            return (try? encoder.encode(part)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
        let text = parts.isEmpty ? output : parts.joined(separator: "\n")
        if result.isError == true { throw BrowserAutomationFailure.failed(name, text) }
        return text
    }

    // MARK: - Actions - Arguments

    /// `arguments` as the JSON object a tool takes: none is an empty one.
    private static func input(_ arguments: String) throws -> String {
        let trimmed = arguments.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "{}" }
        guard case .object? = try? JSONDecoder().decode(DevToolsValue.self, from: Data(trimmed.utf8)) else {
            throw BrowserAutomationFailure.invalidArguments
        }
        return trimmed
    }

    // MARK: - Actions - Launch

    /// The platform's pages, once Crest has launched.
    private func pages() async throws -> any BrowserAutomationWindows {
        if let running { return running }
        let reached: (any BrowserAutomationWindows)? =
            isStopped
            ? nil
            : await withCheckedContinuation { continuation in
                let id = UUID()
                waiting[id] = continuation
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: Self.launchTimeout)
                    self?.waiting.removeValue(forKey: id)?.resume(returning: nil)
                }
            }
        guard let reached else { throw BrowserAutomationFailure.notOpen }
        return reached
    }

    // MARK: - Mutators

    private func resumeWaiting(with pages: (any BrowserAutomationWindows)?) {
        let resumed = waiting
        waiting = [:]
        for continuation in resumed.values { continuation.resume(returning: pages) }
    }
}

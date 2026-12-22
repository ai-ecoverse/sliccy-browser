import Foundation

/// The pages automations reach, as each platform keeps them: a tab's page,
/// loaded when it isn't, settled, and kept running while the work on it
/// lasts. Work on one tab runs one piece at a time, an agent's among them
/// where agents use tabs.
@MainActor
protocol BrowserAutomationPages: AnyObject, Sendable {
    /// The core whose rules automations follow.
    var core: CrestCore { get }

    /// Runs `work` on the page of tab `tabID`, once the work started on that
    /// tab before has finished. Refused for a tab automations may not use, or
    /// one whose page shows no web page.
    func withPage<Value: Sendable>(
        _ tabID: UUID, _ work: @escaping @MainActor (any BrowserAutomationPage) async throws -> Value
    ) async throws -> Value
}

/// The windows automations reach, as each platform shows them: the window in
/// front, which shows what a shortcut asks, and the tabs, Spaces and
/// transient windows it opens. Each refuses with a
/// `BrowserAutomationFailure` what the platform can't do now; which Spaces
/// and tabs a shortcut may use is `BrowserAutomation`'s to decide first.
@MainActor
protocol BrowserAutomationWindows: BrowserAutomationPages {
    /// Returns once a window can show what a shortcut asks, or after a while
    /// when none comes, as while Crest still opens its first window.
    func awaitWindow() async

    /// Runs `work` once a window can show what a shortcut asks: now when one
    /// can, or when the next one comes up, as a Focus that starts while
    /// Crest runs in the background without a window waits for one.
    func onNextWindow(_ work: @escaping @MainActor () async -> Void) async

    /// Whether the window in front shows private browsing.
    var showsPrivateBrowsing: Bool { get }

    /// The Space and tab the window in front shows of the person's own
    /// session, or nil while it shows private browsing or nothing.
    var shownSpaceID: UUID? { get }
    var shownTabID: UUID? { get }

    /// Opens `url` as a new tab of Space `spaceID`, shown in front when
    /// `shows`, and answers the tab.
    func openTab(_ url: URL, in spaceID: UUID, shows: Bool) throws -> UUID

    /// Shows tab `tabID` of Space `spaceID` in front.
    func showTab(_ tabID: UUID, in spaceID: UUID) throws

    /// Closes tab `tabID` of Space `spaceID`, and answers whether it closed,
    /// which a page asking the person whether to leave may keep it from.
    func closeTab(_ tabID: UUID, in spaceID: UUID) async -> Bool

    /// Shows Space `spaceID` in front.
    func showSpace(_ spaceID: UUID) throws

    /// Opens private browsing in front, at `url` when one is given.
    func openPrivateWindow(at url: URL?) throws

    /// Opens `url` in a Quick Window of Space `spaceID`.
    func openQuickWindow(_ url: URL, in spaceID: UUID) throws

    /// Opens `url` in Peek over tab `tabID` of Space `spaceID`, which the
    /// window in front shows.
    func openPeek(_ url: URL, over tabID: UUID, in spaceID: UUID) throws
}

/// A tab's page, as an automation reads and runs it.
@MainActor
protocol BrowserAutomationPage {
    /// The address the page shows now.
    var address: String? { get }

    /// What `body`, the body of an async function, answered in the page's own
    /// world, as JSON, or the failure that stopped it, which is
    /// `BrowserAutomationFailure.timedOut` once it took longer than
    /// `timeout`.
    func evaluate(_ body: String, timeout: Duration) async throws -> Data

    /// What `body` answered in a world of Crest's own, which the page's
    /// scripts can't reach or change, as JSON, as `evaluate` answers.
    func read(_ body: String, timeout: Duration) async throws -> Data
}

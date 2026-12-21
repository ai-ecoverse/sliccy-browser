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
}

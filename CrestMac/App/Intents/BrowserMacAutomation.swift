import AppIntents

/// Where Crest's App Intents, which shortcuts and Siri run, reach the
/// running app: its agents service, which owns each tab's line of work, once
/// the launch built it. An intent that arrives while Crest still launches,
/// as when it launched for that intent, waits for it a while.
@MainActor
final class BrowserMacAutomation {
    // MARK: - Static Variables

    private static let launchTimeout = Duration.seconds(30)

    // MARK: - Variables

    private var running: BrowserMacAgents?
    private var isStopped = false
    private var waiting: [UUID: CheckedContinuation<BrowserMacAgents?, Never>] = [:]

    // MARK: - Actions - Lifecycle

    /// Hands intents `agents` from now on, and to every intent waiting.
    func run(_ agents: BrowserMacAgents) {
        guard !isStopped else { return }
        running = agents
        resumeWaiting(with: agents)
    }

    /// Hands intents nothing more, as Crest quits.
    func stop() {
        isStopped = true
        running = nil
        resumeWaiting(with: nil)
    }

    // MARK: - Actions - Intents

    /// The agents service, once Crest has launched.
    func agents() async throws(BrowserAgentFailure) -> BrowserMacAgents {
        if let running { return running }
        let reached: BrowserMacAgents? =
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
        guard let reached else {
            throw BrowserAgentFailure(String(localized: "Crest isn’t open. Open it and try again."))
        }
        return reached
    }

    // MARK: - Mutators

    private func resumeWaiting(with agents: BrowserMacAgents?) {
        let resumed = waiting
        waiting = [:]
        for continuation in resumed.values { continuation.resume(returning: agents) }
    }
}

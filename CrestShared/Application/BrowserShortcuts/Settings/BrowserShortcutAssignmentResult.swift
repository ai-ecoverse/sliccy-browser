/// What the core answered when a person changed a shortcut. Each answer says
/// what is left for them to decide, so a change is
/// `question = result.question(about: request, …)`.
protocol BrowserShortcutAssignmentResult: Sendable {
    /// What the row of `request` asks, whose keys are written as `caps`, or
    /// nil when the change was made.
    @MainActor
    func question(about request: BrowserShortcutRequest, caps: [KeyCap]) -> BrowserShortcutQuestion?
}

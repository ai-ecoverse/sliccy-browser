/// The shortcut is bound to the command.
struct BrowserShortcutAssigned: BrowserShortcutAssignmentResult {
    // MARK: - Actions - Settings

    @MainActor
    func question(about request: BrowserShortcutRequest, caps: [KeyCap]) -> BrowserShortcutQuestion? { nil }
}

import Foundation

/// The platform keeps the shortcut for something of its own, so no command can
/// have it.
struct BrowserShortcutReserved: BrowserShortcutAssignmentResult {
    // MARK: - Variables

    let shortcut: FixedShortcut

    // MARK: - Actions - Settings

    @MainActor
    func question(about request: BrowserShortcutRequest, caps: [KeyCap]) -> BrowserShortcutQuestion? {
        BrowserShortcutQuestion(
            request: request, caps: caps,
            message: SettingsLabel.keptFor.text.filled(with: String(localized: shortcut.title)),
            answer: .tryOtherKeys)
    }
}

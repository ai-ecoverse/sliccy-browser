import Foundation

/// The core cannot bind the shortcut to anything.
struct BrowserShortcutInvalid: BrowserShortcutAssignmentResult {
    // MARK: - Actions - Settings

    @MainActor
    func question(about request: BrowserShortcutRequest, caps: [KeyCap]) -> BrowserShortcutQuestion? {
        BrowserShortcutQuestion(
            request: request, caps: [], message: String(localized: request.subject.usableKeys), answer: .tryOtherKeys)
    }
}

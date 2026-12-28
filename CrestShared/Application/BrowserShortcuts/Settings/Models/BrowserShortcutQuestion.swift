import Foundation

/// What a row asks before it can do what a person asked for: who has the keys
/// they pressed, or why those can't be used, and the one way on beside
/// Cancel.
struct BrowserShortcutQuestion: Identifiable, Sendable {
    // MARK: - Variables

    let id = UUID()
    let request: BrowserShortcutRequest
    /// The keys it is about, or none for keys that could not be read.
    let caps: [KeyCap]
    let message: String
    let answer: BrowserShortcutAnswer
}

/// A way on from a question a row asks.
struct BrowserShortcutAnswer: Sendable {
    // MARK: - Static Variables

    /// Takes the keys from whoever has them.
    static let replace = BrowserShortcutAnswer(title: SettingsLabel.replaceKeys.text) { model, request in
        model.send(request, takingKeys: true)
    }
    /// Waits for other keys.
    static let tryOtherKeys = BrowserShortcutAnswer(title: SettingsLabel.tryOtherKeys.text) { model, request in
        model.beginRecording(request.subject, in: request.rowID)
    }

    // MARK: - Variables

    let title: LocalizedStringResource
    let give: @MainActor @Sendable (BrowserShortcutSettingsModel, BrowserShortcutRequest) -> Void

    // MARK: - Initializers

    private init(
        title: LocalizedStringResource,
        give: @escaping @MainActor @Sendable (BrowserShortcutSettingsModel, BrowserShortcutRequest) -> Void
    ) {
        self.title = title
        self.give = give
    }
}

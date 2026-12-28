import Foundation

/// What a row of the shortcut settings gives keys to: one command, or every
/// number of a target at once.
protocol BrowserShortcutSubject: Sendable {
    /// What the row and assistive technology call it.
    var title: LocalizedStringResource { get }
    /// What the row says while it waits for the keys.
    var keysPrompt: LocalizedStringResource { get }
    /// Which keys it can have, for a person who pressed others.
    var usableKeys: LocalizedStringResource { get }

    /// The commands it stands for, of those `store` offers.
    @MainActor func commands(in store: BrowserShortcutStore) -> [BrowserCommand]

    /// Gives it `shortcut`, taking it from the commands that hold it only when
    /// `takesKeys`.
    @MainActor
    func assign(
        _ shortcut: BrowserShortcut, takingKeys takesKeys: Bool, in store: BrowserShortcutStore
    ) -> any BrowserShortcutAssignmentResult

    /// Puts it back on its default keys, taking them likewise.
    @MainActor
    func reset(takingKeys takesKeys: Bool, in store: BrowserShortcutStore) -> any BrowserShortcutAssignmentResult

    /// Leaves it without keys.
    @MainActor func clear(in store: BrowserShortcutStore)
}

extension BrowserCommand: BrowserShortcutSubject {
    // MARK: - Variables

    var keysPrompt: LocalizedStringResource { SettingsLabel.pressKeys.text }

    var usableKeys: LocalizedStringResource {
        "Use a function key, or a key with Command, Option, Control, or Shift."
    }

    // MARK: - Actions - Shortcuts

    @MainActor
    func commands(in store: BrowserShortcutStore) -> [BrowserCommand] { [self] }

    @MainActor
    func assign(
        _ shortcut: BrowserShortcut, takingKeys takesKeys: Bool, in store: BrowserShortcutStore
    ) -> any BrowserShortcutAssignmentResult {
        takesKeys ? store.reassign(shortcut, to: self) : store.assign(shortcut, to: self)
    }

    @MainActor
    func reset(takingKeys takesKeys: Bool, in store: BrowserShortcutStore) -> any BrowserShortcutAssignmentResult {
        takesKeys ? store.reclaim(self) : store.reset(self)
    }

    @MainActor
    func clear(in store: BrowserShortcutStore) {
        store.clearShortcut(for: self)
    }
}

extension NumberedSelectionTarget: BrowserShortcutSubject {
    // MARK: - Variables

    var keysPrompt: LocalizedStringResource { SettingsLabel.pressNumber.text }

    var usableKeys: LocalizedStringResource {
        "Use a number from 1 to 9 with Command, Option, Control, or Shift."
    }

    // MARK: - Actions - Shortcuts

    @MainActor
    func commands(in store: BrowserShortcutStore) -> [BrowserCommand] {
        store.bindings.map(\.command).filter { $0.selects == self }.sorted { ($0.number ?? 0) < ($1.number ?? 0) }
    }

    /// The number pressed stands for all of them, so only the keys held with
    /// it matter.
    @MainActor
    func assign(
        _ shortcut: BrowserShortcut, takingKeys takesKeys: Bool, in store: BrowserShortcutStore
    ) -> any BrowserShortcutAssignmentResult {
        guard case .character(let character) = shortcut.key, let number = character.wholeNumberValue,
            commands(in: store).contains(where: { $0.number == number })
        else { return BrowserShortcutInvalid() }
        return store.assign(shortcut.modifiers, toNumbersOf: self, takingKeys: takesKeys)
    }

    @MainActor
    func reset(takingKeys takesKeys: Bool, in store: BrowserShortcutStore) -> any BrowserShortcutAssignmentResult {
        store.resetNumbers(of: self, takingKeys: takesKeys)
    }

    @MainActor
    func clear(in store: BrowserShortcutStore) {
        store.clearNumbers(of: self)
    }
}

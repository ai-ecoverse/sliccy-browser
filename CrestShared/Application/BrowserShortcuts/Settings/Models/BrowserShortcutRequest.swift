/// A change a person asked for in one row of the shortcut settings: keys for
/// its subject, or its default keys back.
struct BrowserShortcutRequest: Sendable {
    // MARK: - Variables

    /// The row it was asked for in, which answers it.
    let rowID: BrowserShortcutRow.ID
    let subject: any BrowserShortcutSubject
    /// The keys pressed, or nil to go back to the default ones.
    let shortcut: BrowserShortcut?

    // MARK: - Actions - Sending

    /// Asks `store` for the change, taking the keys from the commands that
    /// hold them only when `takesKeys`.
    @MainActor
    func send(to store: BrowserShortcutStore, takingKeys takesKeys: Bool) -> any BrowserShortcutAssignmentResult {
        guard let shortcut else { return subject.reset(takingKeys: takesKeys, in: store) }
        return subject.assign(shortcut, takingKeys: takesKeys, in: store)
    }
}

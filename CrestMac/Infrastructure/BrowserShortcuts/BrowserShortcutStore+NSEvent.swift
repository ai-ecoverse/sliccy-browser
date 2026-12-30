import AppKit

extension BrowserShortcutStore {
    /// Resolve live assignments before dispatch, including unassigned defaults.
    /// Disabled commands leave the event available to the focused native control.
    func command(for event: NSEvent, isEnabled: (BrowserCommand) -> Bool) -> BrowserCommand? {
        guard event.type == .keyDown, let shortcut = BrowserShortcut(event: event) else { return nil }
        return command(for: shortcut, isEnabled: isEnabled)
    }

    func command(for shortcut: BrowserShortcut, isEnabled: (BrowserCommand) -> Bool) -> BrowserCommand? {
        guard shortcut.isValid else { return nil }
        let assigned = commands(assignedTo: shortcut)
        if !assigned.isEmpty { return assigned.first(where: isEnabled) }
        return commands(alsoAnsweringTo: shortcut).first(where: isEnabled)
    }
}

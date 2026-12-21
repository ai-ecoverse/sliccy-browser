import SwiftUI

/// The Space manager's button in the Space switcher's corner at the page's
/// edge, across from the Library button: lays every Space out over the window,
/// or takes them away while they show, as Show Spaces in the menu bar does. A
/// window that can't run that command has no button.
struct BrowserSidebarSpaceManagerButton: View {
    // MARK: - Variables

    @Environment(\.browserWindowCommands) private var commands

    var body: some View {
        if let commands, commands.actions.canPerform(.showSpaces) {
            Button(.showSpaces) { commands.actions.perform(.showSpaces) }
                .help(Text(verbatim: help(in: commands)))
                .accessibilityIdentifier("space-manager-button")
        }
    }

    // MARK: - Actions - Naming

    /// The command's title, and the keys the person runs it by.
    private func help(in commands: BrowserWindowCommands) -> String {
        let title = ShortcutCommand.showSpaces.title()
        guard let shortcut = commands.shortcuts?.shortcut(for: .showSpaces) else { return title }
        return "\(title) (\(shortcut.displayString))"
    }
}

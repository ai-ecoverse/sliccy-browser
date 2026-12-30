import SwiftUI

/// The hardware keyboard's menus: Crest's commands as the core's
/// `ShortcutMenu`s lay them out, which act on the focused window, or on the
/// app while none has the keyboard. A command shows here where the device
/// offers it, with the title, symbol and keys the core gives it. In File and
/// View they take the place of the system's items for the same things: no group
/// here joins one of the system's, whose keys would clash (`MobileMenuKeys`).
struct MobileBrowserCommands: Commands {
    // MARK: - Variables

    let shortcuts: BrowserShortcutStore
    let application: MobileApplicationActionPerformer
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.mobileCommands) private var focused

    private var keys: MobileMenuKeys { MobileMenuKeys(shortcuts: shortcuts) }

    private var commands: MobileCommandActions {
        application.openWindow = openWindow
        application.windowCommands = focused
        return application.commands
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            items(of: .file, leavingOut: MobileMenuKeys.isOnMac ? .closeTabOrWindow : nil)
        }
        // A Mac's Close has ⌘W, so Close Tab takes its place there.
        CommandGroup(replacing: .saveItem) {
            if MobileMenuKeys.isOnMac {
                MobileCommandMenuItems(groups: [[.closeTabOrWindow]], keys: keys, commands: commands)
            }
        }
        // The core's File menu holds Print.
        CommandGroup(replacing: .printItem) {}
        CommandGroup(replacing: .sidebar) { items(of: .view) }
        menu(.navigate)
        menu(.tabs)
        menu(.spaces)
        menu(.page)
        menu(.develop)
    }

    // MARK: - Actions - Menus

    /// A menu of its own for `menu`, while it has anything to show.
    @CommandsBuilder
    private func menu(_ menu: ShortcutMenu) -> some Commands {
        if menu.groups.joined().contains(where: { commands.reading(of: $0) != nil }) {
            CommandMenu(Text(menu.title)) { items(of: menu) }
        }
    }

    private func items(of menu: ShortcutMenu, leavingOut command: BrowserCommand? = nil) -> some View {
        MobileCommandMenuItems(
            groups: menu.groups.map { $0.filter { $0 != command } }, keys: keys, commands: commands)
    }
}

/// The items of one menu, with a separator between its groups. The items
/// follow what the core says of their commands as the window changes.
private struct MobileCommandMenuItems: View {
    // MARK: - Variables

    let groups: [[BrowserCommand]]
    let keys: MobileMenuKeys
    let commands: MobileCommandActions

    var body: some View {
        let groups =
            groups
            .map { $0.compactMap { commands.reading(of: $0) } }
            .filter { !$0.isEmpty }
        ForEach(groups.indices, id: \.self) { index in
            if index > groups.startIndex { Divider() }
            ForEach(groups[index], id: \.call.command) { reading in
                // The command's other chords have hidden items of their own:
                // `MobileApplicationDelegate`.
                item(reading, keys: keys.keys(for: reading.call.command)?.keyboardShortcut)
            }
        }
    }

    // MARK: - Actions - Items

    /// The item that runs the command of `reading` on `keys`: checked while
    /// what the command shows is showing, and dimmed while its keys would do
    /// nothing.
    @ViewBuilder
    private func item(_ reading: CommandReading, keys: KeyboardShortcut?) -> some View {
        let run = { commands.perform(reading.call.command) }
        if reading.isOn != nil, reading.title == nil {
            Toggle(isOn: Binding(get: { reading.isMarked }, set: { _ in run() })) { label(reading) }
                .keyboardShortcut(keys)
                .disabled(!reading.answersKeys)
        } else {
            Button(action: run) { label(reading) }
                .keyboardShortcut(keys)
                .disabled(!reading.answersKeys)
        }
    }

    private func label(_ reading: CommandReading) -> some View {
        Label {
            Text(verbatim: reading.menuTitle)
        } icon: {
            Image(systemName: reading.call.command.symbol)
        }
    }
}

import SwiftUI

extension View {
    /// Shows, at the end of a menu's row, the keys the person runs `command`
    /// by now, as the menu bar writes them. A row whose keys would act on
    /// something else shows none.
    ///
    /// Crest's shell takes a command's keys before any view sees them, so the
    /// row shows them without running anything a second time.
    func menuKeys(of command: BrowserCommand) -> some View {
        modifier(CommandMenuKeys(command: command))
    }

    /// Shows `keys` as `menuKeys(of:)` does, for a row the core gave them.
    func menuKeys(_ keys: KeyCombination?) -> some View {
        modifier(MenuKeys(shortcut: keys.map(BrowserShortcut.init)))
    }
}

private struct CommandMenuKeys: ViewModifier {
    // MARK: - Variables

    let command: BrowserCommand

    @Environment(\.browserShortcuts) private var shortcuts
    @Environment(\.commandKeysActHere) private var keysActHere

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content.modifier(MenuKeys(shortcut: keysActHere ? shortcuts?.shortcut(for: command) : nil))
    }
}

/// The iPhone and iPad's keys belong to their own menu bar, where the same
/// combination on a second control would take them from it.
private struct MenuKeys: ViewModifier {
    // MARK: - Variables

    let shortcut: BrowserShortcut?

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        #if os(macOS)
            content.keyboardShortcut(shortcut?.keyboardShortcut)
        #else
            content
        #endif
    }
}

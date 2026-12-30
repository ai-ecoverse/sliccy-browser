import Foundation

/// The keys the menu bar's items hold. UIKit throws while the app launches
/// when two items of one menu group have the same keys, and leaves out a whole
/// group when one of its items has keys another group holds. So an item whose
/// keys the system's menus or an earlier command hold goes without them.
@MainActor
struct MobileMenuKeys {
    // MARK: - Static Variables

    /// The keys the system's menus hold on iPad and on a Mac.
    private static let systemKeys: Set<BrowserShortcut> = [
        BrowserShortcut(key: .character(","), modifiers: .command),
        BrowserShortcut(key: .character("o"), modifiers: .command),
        BrowserShortcut(key: .character("z"), modifiers: .command),
        BrowserShortcut(key: .character("z"), modifiers: [.command, .shift]),
        BrowserShortcut(key: .character("x"), modifiers: .command),
        BrowserShortcut(key: .character("c"), modifiers: .command),
        BrowserShortcut(key: .character("v"), modifiers: .command),
        BrowserShortcut(key: .character("v"), modifiers: [.command, .option, .shift]),
        BrowserShortcut(key: .character("a"), modifiers: .command),
        BrowserShortcut(key: .character("?"), modifiers: .command),
    ]

    /// The keys a Mac's menus hold besides.
    private static let macSystemKeys: Set<BrowserShortcut> = [
        BrowserShortcut(key: .character("h"), modifiers: .command),
        BrowserShortcut(key: .character("h"), modifiers: [.command, .option]),
        BrowserShortcut(key: .character("q"), modifiers: .command),
        BrowserShortcut(key: .character("m"), modifiers: .command),
        BrowserShortcut(key: .character("f"), modifiers: [.command, .control]),
    ]

    private static let closeKeys = BrowserShortcut(key: .character("w"), modifiers: .command)

    static let isOnMac = ProcessInfo.processInfo.isiOSAppOnMac

    // MARK: - Variables

    let shortcuts: BrowserShortcutStore

    // MARK: - Actions - Keys

    /// The keys `command`'s item holds.
    func keys(for command: BrowserCommand) -> BrowserShortcut? {
        shortcuts.shortcut(for: command).flatMap { keys($0, for: command) }
    }

    /// The other keys of `command`, which hidden items hold.
    func alternates(for command: BrowserCommand) -> [BrowserShortcut] {
        shortcuts.alternates(for: command).compactMap { keys($0, for: command) }
    }

    /// `shortcut` as `command`'s item holds it, or nil where a system item or
    /// another command's holds the same keys.
    func keys(_ shortcut: BrowserShortcut, for command: BrowserCommand) -> BrowserShortcut? {
        if Self.systemKeys.contains(shortcut) { return nil }
        if Self.isOnMac {
            if Self.macSystemKeys.contains(shortcut) { return nil }
            if shortcut == Self.closeKeys, command != .closeTabOrWindow { return nil }
        }
        let holder =
            shortcuts.commands(assignedTo: shortcut).first ?? shortcuts.commands(alsoAnsweringTo: shortcut).first
        return holder == nil || holder == command ? shortcut : nil
    }
}

import SwiftUI

/// UIKit builds the menu bar from these groups and the system's own. It throws
/// while the app launches when two items of one group have the same keys, and
/// leaves out a whole group when one of its items has keys another group
/// holds. So no group here joins one of the system's, and `keys(_:for:)` takes
/// the keys from an item that would clash.
struct MobileBrowserCommands: Commands {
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

    let shortcuts: BrowserShortcutStore
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.mobileBrowserCommandContext) private var context

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(
                "New Window",
                systemImage: BrowserCommand.newWindow.symbol
            ) {
                openWindow(value: MobileWindowRequest())
            }
            .keyboardShortcut(shortcut(.newWindow))

            Button(
                "New Tab",
                systemImage: BrowserCommand.newTab.symbol
            ) {
                context?.openNewTab()
            }
            .keyboardShortcut(shortcut(.newTab))
            .disabled(context == nil)

            Button(
                context?.isPrivateBrowsing == true
                    ? "Leave Private Browsing" : "Private Browsing",
                systemImage: BrowserCommand.newPrivateWindow.symbol
            ) {
                context?.togglePrivateBrowsing()
            }
            .keyboardShortcut(shortcut(.newPrivateWindow))
            .disabled(context == nil)

            if !isOnMac { button(.closeTabOrWindow) }
        }

        // A Mac's Close has ⌘W, so Close Tab takes its place there.
        if isOnMac {
            CommandGroup(replacing: .saveItem) {
                button(.closeTabOrWindow)
            }
        }

        CommandMenu("Navigate") {
            Button(
                "Open Location",
                systemImage: BrowserCommand.openLocation.symbol
            ) {
                context?.openLocation()
            }
            .keyboardShortcut(shortcut(.openLocation))
            .disabled(context == nil)

            Divider()

            button(.back)
            alias(.back, "Back (Arrow)")
            button(.forward)
            alias(.forward, "Forward (Arrow)")
            button(.reloadPage)
            button(.stopLoading)
            button(.reloadFromOrigin)
        }

        CommandMenu("Tabs") {
            button(.toggleSelectedTabPinned)
            button(.duplicateTab)
            button(.reopenClosedTab)
            button(.clearOtherTabs)
            button(.clearAllTabs)
            button(.archiveTab)

            Divider()

            button(.previousTab)
            button(.nextTab)
            alias(.previousTab, "Previous Tab (Bracket)")
            alias(.nextTab, "Next Tab (Bracket)")
            button(.mostRecentTab)
            button(.mostRecentTabBackward)

            Divider()

            button(.splitWithNextTab)
            button(.focusNextSplitCard)
            button(.focusPreviousSplitCard)
            button(.moveSplitCardLeft)
            button(.moveSplitCardRight)
            button(.removeTabFromSplit)
            button(.separateSplitTabs)

            Divider()

            ForEach(1...9, id: \.self) { number in
                let command = BrowserCommand.selecting(.tab, number: number)
                Button("Select Tab \(number)", systemImage: "\(number).square") {
                    if let tabID = context?.selection(of: command)?.tabID {
                        context?.selectTab(tabID)
                    }
                }
                .keyboardShortcut(tabSelectionShortcut(number))
                .disabled(context?.selection(of: command) == nil)
            }
        }

        CommandMenu("Spaces") {
            button(.previousSpace)
            button(.nextSpace)

            Divider()

            ForEach(1...9, id: \.self) { number in
                let command = BrowserCommand.selecting(.space, number: number)
                Button("Select Space \(number)", systemImage: "\(number).square") {
                    if let selection = context?.selection(of: command) {
                        context?.selectSpace(selection.spaceID)
                    }
                }
                .keyboardShortcut(spaceSelectionShortcut(number))
                .disabled(context?.selection(of: command) == nil)
            }
        }

        CommandMenu("Page") {
            button(.toggleReaderMode)
            button(.toggleContentBlocking)
            button(.blockElement)
            button(.showBlockedElements)

            Divider()

            button(.findInPage)

            Divider()

            button(.zoomIn)
            button(.zoomOut)
            button(.actualSize)

            Divider()

            button(.copyPageLink)
            button(.copyPageLinkAsMarkdown)
        }

        CommandGroup(replacing: .printItem) {
            button(.printPage)
        }

        CommandGroup(replacing: .sidebar) {
            Toggle(
                isOn: Binding(
                    get: { context?.isTranslationToolbarVisible == true },
                    set: { context?.setTranslationToolbarVisible($0) }
                )
            ) {
                Label(
                    "Show Translation Toolbar",
                    systemImage: BrowserCommand.toggleTranslationToolbar.symbol)
            }
            .keyboardShortcut(shortcut(.toggleTranslationToolbar))
            .disabled(context?.canPerform(.toggleTranslationToolbar) != true)

            button(.toggleSidebar)
            button(.collapseAllFolders)
            button(.showHistory)
            button(.showArchive)
            button(.showDownloads)
        }
    }

    /// The menu's item for `command`: its title and symbol, the window's
    /// action from the platform's command table and the person's chord,
    /// enabled while the window can run it.
    @ViewBuilder
    private func button(_ command: BrowserCommand) -> some View {
        if let action = MobileBrowserCommand.of(command) {
            Button(
                action.menuTitle(context) ?? command.menuTitle ?? command.title,
                systemImage: command.symbol
            ) {
                context?.perform(command)
            }
            .keyboardShortcut(shortcut(command))
            .disabled(context?.canPerform(command) != true)
        }
    }

    /// The second chord `command` answers to while it holds its default one,
    /// which runs and enables as the command's own item does.
    @ViewBuilder
    private func alias(_ command: BrowserCommand, _ title: LocalizedStringResource) -> some View {
        if let alternate = shortcuts.alternates(for: command).first {
            Button(title, systemImage: command.symbol) {
                context?.perform(command)
            }
            .keyboardShortcut(keys(alternate, for: command))
            .disabled(context?.canPerform(command) != true)
        }
    }

    private func shortcut(
        _ command: BrowserCommand
    ) -> KeyboardShortcut? {
        shortcuts.shortcut(for: command).flatMap { keys($0, for: command) }
    }

    private var isOnMac: Bool { ProcessInfo.processInfo.isiOSAppOnMac }

    /// `shortcut` as `command`'s item binds it, or nil where a system item or
    /// another command's holds the same keys.
    func keys(_ shortcut: BrowserShortcut, for command: BrowserCommand) -> KeyboardShortcut? {
        if Self.systemKeys.contains(shortcut) { return nil }
        if isOnMac {
            if Self.macSystemKeys.contains(shortcut) { return nil }
            if shortcut == Self.closeKeys, command != .closeTabOrWindow { return nil }
        }
        let holder = shortcuts.commands(assignedTo: shortcut).first { MobileBrowserCommand.bindsKeys(of: $0) }
        return holder == nil || holder == command ? shortcut.keyboardShortcut : nil
    }

    private func tabSelectionShortcut(_ number: Int) -> KeyboardShortcut? {
        BrowserCommand.selecting(.tab, number: number).flatMap(shortcut)
    }

    private func spaceSelectionShortcut(_ number: Int) -> KeyboardShortcut? {
        BrowserCommand.selecting(.space, number: number).flatMap(shortcut)
    }
}

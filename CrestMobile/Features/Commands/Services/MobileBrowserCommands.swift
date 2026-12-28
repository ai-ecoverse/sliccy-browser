import SwiftUI

struct MobileBrowserCommands: Commands {
    let shortcuts: BrowserShortcutStore
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.mobileBrowserCommandContext) private var context

    var body: some Commands {
        CommandGroup(after: .newItem) {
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

            button(.closeTabOrWindow)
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

        CommandGroup(after: .sidebar) {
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
            .keyboardShortcut(alternate.keyboardShortcut)
            .disabled(context?.canPerform(command) != true)
        }
    }

    private func shortcut(
        _ command: BrowserCommand
    ) -> KeyboardShortcut? {
        shortcuts.keyboardShortcut(for: command)
    }

    private func tabSelectionShortcut(_ number: Int) -> KeyboardShortcut? {
        BrowserCommand.selecting(.tab, number: number).flatMap(shortcut)
    }

    private func spaceSelectionShortcut(_ number: Int) -> KeyboardShortcut? {
        BrowserCommand.selecting(.space, number: number).flatMap(shortcut)
    }
}

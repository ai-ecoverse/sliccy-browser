import AppKit
import SwiftUI

// MARK: - Types

/// The commands of the window a view is in, as its menu bar runs them, with
/// the keys the person set for them.
struct BrowserWindowCommands {
    let actions: BrowserCommandActions
    let shortcuts: BrowserShortcutStore?
    /// Whether the view is part of a Peek, which Close Tab's keys close.
    var isInPeek = false

    // MARK: - Actions - Keys

    /// Whether `command`'s keys, pressed now, would do what a control that
    /// runs it here does. The sidebar's selection takes some keys while it has
    /// the keyboard, and Close Tab closes what stands in front of the shown
    /// tab before the tab.
    @MainActor func keysRun(_ command: BrowserCommand) -> Bool {
        if let shortcut = shortcuts?.shortcut(for: command), actions.sidebarSelectionTakes(shortcut) { return false }
        return command != .closeTabOrWindow || isInPeek || actions.closesShownTab
    }

    /// The keys the row of an AppKit menu that runs `command` shows: those the
    /// person set, while they do what the row does.
    @MainActor func menuKeys(of command: BrowserCommand) -> BrowserShortcut? {
        keysRun(command) ? shortcuts?.shortcut(for: command) : nil
    }
}

extension EnvironmentValues {
    /// The commands of the window a view is in; nil outside a window that
    /// runs them.
    @Entry var browserWindowCommands: BrowserWindowCommands? = nil
}

/// The commands as they run in one place: a browser window, a Quick Window, or
/// the application while neither has the keyboard. The menu bar, keys, the
/// palette and every button ask it the same way. The core says what each
/// command would do there and runs it; what it leaves to the Mac comes back to
/// the window's `BrowserMacActionPerformer`. Nothing here is named for one
/// command.
@MainActor
struct BrowserCommandActions {
    // MARK: - Variables

    let browser: BrowserStore
    let pages: BrowserPagePool
    let chrome: BrowserChromeState
    /// The shell's windows; nil where no window can open, such as outside a
    /// shell window.
    let windows: BrowserMacWindows?
    var spaceAccess = BrowserSpaceAccessController()
    /// Whether the commands run in the browser window the stores belong to,
    /// which the core knows. A Quick Window it knows by its page, and with
    /// neither, only what needs no window runs.
    var isInBrowserWindow = true
    /// The window a Quick Window hands its page back to, and the one the
    /// commands run in otherwise.
    var targetWindowID: UUID?
    /// The page a Quick Window in front shows, which the page commands act on
    /// in place of the browser window's; nil in a browser window.
    var quickWindowPage: BrowserPage?
    /// The Space the commands act on where it isn't the one the window shows,
    /// as on the Space manager's cards.
    var spaceID: UUID?
    /// What has the keyboard in place of a browser window or over it: a Quick
    /// Window, an extension's popup or a window that browses nothing.
    var windowsInFront: [CommandFront] = []
    /// Whether a person pressed keys for the command, rather than picking it
    /// in a menu, the palette or a button.
    var fromKeys = false
    /// Which way the cards are laid out, for the commands that name a side of
    /// the screen.
    var layoutDirection: LayoutDirection = CrestPlatformLayout.readsRightToLeft ? .rightToLeft : .leftToRight
    /// The window's kept answers, which its views draw; nil where each
    /// question is asked anew, as a key or an open menu asks it.
    var readings: CommandReadingsModel?

    /// The page the page commands act on: a Quick Window's in front, or else
    /// the one the window's pool names, a Peek open over the active tab or
    /// the tab's own page.
    var commandPage: BrowserPage? {
        isInBrowserWindow ? pages.commandPage : quickWindowPage
    }

    /// The page the window shows: a Quick Window's in front, or else the
    /// active tab's, even under a Peek. Reader, translation and engine moves
    /// act on it.
    var shownPage: BrowserPage? {
        isInBrowserWindow ? pages.activePage : quickWindowPage
    }

    /// The engines the shown page can move to: every registered engine but
    /// its own, so the choice is there before any page opens on the others.
    var pageEngineMoves: [EngineKind] {
        shownPage?.corePage.otherEngines ?? []
    }

    /// Whether a key no command claims may go on to the page in front and its
    /// engine, as an extension's shortcut does: not while the layout editor
    /// covers the window.
    var passesUnclaimedKeys: Bool {
        !isInBrowserWindow || chrome.layoutEditor == nil
    }

    /// Whether Close Tab, run now, closes the shown tab, with nothing in front
    /// of it to close first and the window left to show others.
    var closesShownTab: Bool {
        guard !chrome.isCommandPalettePresented, pages.peekPage == nil, pages.closingSidebarSelection == nil,
            let tab = browser.shownTab, let space = browser.shownSpace
        else { return false }
        return !browser.closingLeavesOnlyTheWindow(tab.id, in: space.id)
    }

    // MARK: - Actions - Reading

    /// What `command` would do now, or nil where this device doesn't offer it.
    func reading(of command: BrowserCommand) -> CommandReading? {
        if let readings { return readings.reading(of: command) }
        // The core steps through the history it was last told of.
        commandPage?.refreshNavigationState()
        return try? browser.core.query(CommandReadings(context: context, only: command)).first
    }

    /// Whether `command` runs now. A disabled split shortcut, for one, must
    /// leave text selection alone.
    func canPerform(_ command: BrowserCommand) -> Bool {
        reading(of: command)?.canPerform == true
    }

    /// Whether `command`'s keys do anything now: it can run, or the core's
    /// refusal of it tells the person why it can't, such as a full pinned
    /// section. A menu row for it still stays dimmed.
    func answersKeys(of command: BrowserCommand) -> Bool {
        reading(of: command)?.answersKeys == true
    }

    /// Whether the sidebar's selection has this window's keyboard and does
    /// something of its own with `shortcut`, before any command.
    func sidebarSelectionTakes(_ shortcut: BrowserShortcut) -> Bool {
        BrowserTabSelectionKey.of(shortcut) != nil
            && browser.tabMultiSelection.hasKeyboard(in: pages.presentationWindow)
    }

    /// Whether the Library shows `surface` now.
    func showsUtility(_ surface: BrowserUtilitySurface) -> Bool {
        chrome.utilityPresentation.surface == surface
    }

    // MARK: - Actions - Performing

    /// Runs `command` when the window and its page allow it, or when the core's
    /// refusal is what the person should hear, putting an open palette away
    /// first unless the command opens or closes it itself. What opens for it,
    /// such as the share sheet, comes out of `origin`, the button pressed.
    func perform(_ command: BrowserCommand, from origin: BrowserLayoutAnchor? = nil) {
        var asked = self
        asked.readings = nil
        guard asked.answersKeys(of: command) else { return }
        if !command.managesPalette { chrome.dismissCommandPalette() }
        if isInBrowserWindow, slidesToSpace(of: command) { return }
        let shown = (session: browser.sessionRevision, spaceID: browser.selectedSpaceID)
        let context = asked.context
        let run = { _ = browser.perform(command, in: context) }
        chrome.answering(origin) {
            // A folder folds and unfolds where it stands.
            if command.section == .folders { CrestMotion.perform(.disclosure) { run() } } else { run() }
        }
        guard isInBrowserWindow, browser.sessionRevision != shown.session else { return }
        pages.reconcile()
        if browser.selectedSpaceID != shown.spaceID {
            pages.selectSpace(accessController: spaceAccess)
        } else {
            pages.select()
        }
    }

    /// Slides the sidebar's pager to the Space `command` leads to, where the
    /// pager shows, and answers whether it did. It selects the Space once the
    /// slide lands, so the slide doesn't wait for the window to lay the Space
    /// out.
    private func slidesToSpace(of command: BrowserCommand) -> Bool {
        let pager = chrome.spacePagerPresentation
        let slides =
            if let direction = command.spaceDirection {
                pager.chooseAdjacent(direction)
            } else if command.selects == .space {
                browser.core.numberedSelections(windowID: browser.windowID)[command].map { pager.choose($0.spaceID) }
                    ?? false
            } else {
                false
            }
        // Keys bring a hidden sidebar out for a moment, as the core asks for a
        // Space it shows itself.
        if slides, fromKeys { chrome.requestSpaceShortcutSidebar() }
        return slides
    }

    /// Runs `command` picked in the palette. The pick puts the palette away
    /// first, so the command acts on the window behind it, as Close Tab
    /// closes the tab rather than only the palette. One the core refuses for a
    /// reason the person should hear, such as a full pinned section, says it.
    func performFromPalette(_ command: BrowserCommand) -> Bool {
        var asked = self
        asked.readings = nil
        guard asked.answersKeys(of: command) else { return false }
        chrome.dismissCommandPalette()
        perform(command)
        return true
    }

    /// The palette's commands and actions in this window. Its settings
    /// pages open through `openSettings`, which the window's Settings
    /// presentation owns.
    func paletteRegistry(
        shortcuts: BrowserShortcutStore?,
        openSettings: @escaping (BrowserSettingsDestination) -> Bool = { _ in false }
    ) -> BrowserCommandPaletteCommandRegistry {
        BrowserCommandPaletteCommandRegistry(
            keyCaps: { shortcuts?.keyCaps(for: $0) ?? [] },
            perform: performFromPalette,
            openSettings: openSettings,
            copy: chrome.copy,
            externalApplicationName: externalApplicationName,
            openExternalApplication: openExternalApplication
        )
    }

    // MARK: - Actions - Choices

    /// Opens a blank Quick Window in the Space this window shows, over the
    /// window the person is in in the app `source`, and answers its identity.
    func openQuickWindow(over source: BrowserQuickWindowSourceApp?) -> UUID? {
        guard let space = browser.shownSpace else { return nil }
        return windows?.openQuickWindow(
            .empty(spaceAssignment: BrowserSpaceRuntimeAssignment(space: space), targetWindowID: targetWindowID),
            over: source)
    }

    /// Moves the shown page to `engine`, which loads what it showed there.
    func movePage(to engine: EngineKind) {
        shownPage?.corePage.move(to: engine)
    }

    /// Shows the tab or split a held Most Recent Tab shortcut chose.
    func selectRecentTab(_ item: RecentTabItem) {
        guard browser.showRecentTab(item) else { return }
        pages.select()
    }

    /// Shows the Space `spaceID`, which a menu names.
    func selectSpace(_ spaceID: UUID) {
        guard !chrome.spacePagerPresentation.choose(spaceID) else { return }
        let previousSpaceID = browser.selectedSpaceID
        browser.selectSpace(spaceID)
        guard browser.selectedSpaceID != previousSpaceID else { return }
        pages.selectSpace(accessController: spaceAccess)
    }
}

extension BrowserCommandActions: BrowserCommandRunner {
    func perform(_ command: BrowserCommand, inSpace spaceID: UUID) {
        var asked = self
        asked.spaceID = spaceID
        asked.perform(command)
    }
}

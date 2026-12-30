import AppKit

extension BrowserMacShell {
    // MARK: - Variables

    /// The commands as they run where the person is; nil before the shell has
    /// windows.
    var keyActions: BrowserCommandActions? {
        windows?.keyActions
    }

    /// Whether the application can check for updates, which an isolated
    /// launch without an update feed cannot.
    var canCheckForUpdates: Bool {
        application?.softwareUpdates.isEnabled == true
    }

    // MARK: - Actions - Shortcuts

    /// Runs the Crest command `event`'s chord is bound to, or an engine
    /// binding no Crest command claims, such as an extension's, and answers
    /// whether it was taken. The shell is offered every key down before any
    /// view sees it, when an engine is about to hand one to a page, and when
    /// the menu bar's items let one go; `stage` says which.
    ///
    /// Before a page, the command's preference decides, as in other browsers:
    /// Prefer Crest runs it now; Use Both runs it on a quick second press of
    /// keys the page kept; otherwise the page's engine hands a key the page
    /// lets go to the menu bar, which runs the command then. Crest's own
    /// views, such as the location field or the sidebar, get every Crest
    /// shortcut before they see the key. Text editing keys bound to a command
    /// always reach the focused page or field first, and the menu bar runs the
    /// command when the field has nothing to do with them.
    func handleShortcut(_ event: NSEvent, at stage: BrowserMacKeyStage) -> Bool {
        // While a Most Recent Tab shortcut is held, its keys are the
        // switcher's and no page or command sees them.
        if event.type == .keyDown, recentTabSwitcher.handleKeyDown(event) { return true }
        // A sidebar selection takes the keys it answers, such as Command-D
        // duplicating it, before any command claims them.
        if BrowserTabSelectionMonitor.SelectionView.takesKey(event) { return true }
        guard let windows, let application, event.type == .keyDown,
            NSApp.modalWindow == nil, NSApp.keyWindow?.attachedSheet == nil,
            !(NSApp.keyWindow?.firstResponder is BrowserShortcutKeyCatcherView),
            let shortcut = BrowserShortcut(event: event), shortcut.isValid
        else { return false }
        if shortcut == FixedShortcut.quit.shortcut {
            confirmPersonsQuit()
            return true
        }
        guard !isQuitting else { return true }
        // A focused Chromium page keeps the window-cycling key from AppKit,
        // so it cycles here for every page.
        if BrowserMacWindowCycling.cycle(for: event) { return true }
        // The application menu runs Settings once a page lets the key go.
        if !stage.pageSeesFirst, shortcut == FixedShortcut.settings.shortcut {
            choose(.settings)
            return true
        }
        // Inspector, extension popup and system dialog responders are not a
        // browser workspace. Their editing and close shortcuts stay local.
        let context = windows.activeContext
        guard context != nil || windows.isQuickWindowKey else { return false }
        if let command = application.shortcuts.command(for: event, isEnabled: answersKeys(of:)) {
            if stage.viewSeesFirst, application.shortcuts.yieldsToTextEditing(command) { return false }
            if stage.pageSeesFirst, !runsBeforePage(command, pressed: event, shortcut: shortcut) { return false }
            if event.isARepeat, !application.shortcuts.repeatsWhileHeld(command) { return true }
            if let direction = command.recentTabDirection,
                recentTabSwitcher.begin(direction: RecentTabSwitchDirection(direction))
            {
                return true
            }
            perform(command, fromKeys: true)
            return true
        }
        // A key no page may have stays Crest's while its command has nothing
        // to do, such as Control-Tab with one tab open. Text editing keys
        // bound to one, such as Command-Z, still edit.
        if let command = application.shortcuts.command(for: event, isEnabled: \.isReservedFromPages),
            !application.shortcuts.yieldsToTextEditing(command)
        {
            return true
        }
        // What no Crest command claims can belong to the engine, such as an
        // extension's binding in the Space of the page in front: a key Quick
        // Window's page, a Peek, or the active tab. It goes ahead of the page,
        // as an extension's shortcut expects.
        let actions = windows.keyActions
        guard actions.passesUnclaimedKeys, let page = actions.commandPage else { return false }
        return engineHost.handleUnclaimedShortcut(event, page: page)
    }

    /// Whether `command` runs before the focused page sees `event`, a press of
    /// `shortcut`: its preference is Prefer Crest, or it is Use Both and this
    /// presses again keys the page kept. Any other Use Both press is one the
    /// page sees first, unless an input method is composing text there.
    private func runsBeforePage(_ command: BrowserCommand, pressed event: NSEvent, shortcut: BrowserShortcut) -> Bool {
        guard let preference = application?.shortcuts.preference(for: command) else { return false }
        if preference.runsBeforePage { return true }
        guard preference.takesSecondPress,
            (NSApp.keyWindow?.firstResponder as? NSTextInputClient)?.hasMarkedText() != true
        else { return false }
        if pageKeptShortcut.isSecondPress(event, of: command, shortcut: shortcut) { return true }
        pageKeptShortcut.pageSees(event, of: command, shortcut: shortcut)
        return false
    }

    /// Takes `event` at the menu bar before any item matches it, and answers
    /// whether it was taken. A press a page let go is no longer one it kept,
    /// and one whose second press already ran its command is dropped. Text
    /// editing keys bound to a command go to the Edit menu's item while the
    /// focused page or field takes text and the item can act, and to the
    /// command otherwise, wherever its menu sits.
    func menuBarReceives(_ event: NSEvent, editMenu: NSMenu?) -> Bool {
        if pageKeptShortcut.pageLetGo(event) { return true }
        guard let application, event.type == .keyDown, let shortcut = BrowserShortcut(event: event),
            let command = application.shortcuts.command(for: shortcut, isEnabled: answersKeys(of:))
        else { return false }
        let leavesOutRepeat = event.isARepeat && !application.shortcuts.repeatsWhileHeld(command)
        guard application.shortcuts.yieldsToTextEditing(command) else {
            if canPerform(command) || leavesOutRepeat { return leavesOutRepeat }
            // Its item is dimmed, so the keys say why themselves.
            perform(command, fromKeys: true)
            return true
        }
        if (NSApp.keyWindow?.firstResponder as? NSView)?.inputContext != nil, let editMenu,
            let item = editMenu.items.first(where: { BrowserShortcut(keyEquivalentOf: $0) == shortcut })
        {
            editMenu.update()
            if item.isEnabled, let action = item.action, NSApp.sendAction(action, to: item.target, from: item) {
                return true
            }
        }
        if !leavesOutRepeat { perform(command, fromKeys: true) }
        return true
    }

    // MARK: - Actions - Commands

    /// What `command` would do where the person is, or nil while nothing runs:
    /// as a quit is prepared, or a modal window or sheet is up.
    func reading(of command: BrowserCommand) -> CommandReading? {
        guard !isQuitting, NSApp.modalWindow == nil, NSApp.keyWindow?.attachedSheet == nil else { return nil }
        return keyActions?.reading(of: command)
    }

    /// Whether `command` can run now.
    func canPerform(_ command: BrowserCommand) -> Bool {
        reading(of: command)?.canPerform == true
    }

    /// Whether `command`'s keys do anything now: it can run, or its refusal
    /// tells the person why it can't.
    private func answersKeys(of command: BrowserCommand) -> Bool {
        reading(of: command)?.answersKeys == true
    }

    /// Runs `command` where the person is. `fromKeys` says a person pressed
    /// keys for it, rather than picking it in the menu bar.
    func perform(_ command: BrowserCommand, fromKeys: Bool) {
        guard answersKeys(of: command), var actions = keyActions else { return }
        actions.fromKeys = fromKeys
        actions.perform(command)
    }

    // MARK: - Actions - Engine window requests

    /// Focuses the key window's location field.
    func focusLocation() {
        perform(.openLocation, fromKeys: false)
    }

    /// Crest keeps a page by pinning its tab.
    func bookmarkActivePage() {
        perform(.toggleSelectedTabPinned, fromKeys: false)
    }

    /// Shows the key window's launcher, which searches its tabs.
    func showTabSearch() {
        windows?.activeContext?.chrome.presentCommandPalette()
    }

    // MARK: - Actions - Application

    /// The application's own menu bar rows as they are where the person is.
    var appMenuReadings: [AppMenuReading] {
        guard let actions = keyActions else { return [] }
        let question = AppMenuReadings(context: actions.context, canCheckForUpdates: canCheckForUpdates)
        return (try? actions.browser.core.query(question)) ?? []
    }

    /// What the application's own row `action` does now, or nil where this
    /// device doesn't offer it.
    func reading(of action: AppMenuAction) -> AppMenuReading? {
        appMenuReadings.first { $0.action == action }
    }

    /// Runs the application's own row `action` where the person is, when it
    /// can be chosen.
    func choose(_ action: AppMenuAction) {
        guard let actions = keyActions else { return }
        actions.browser.choose(.appMenuChoice(AppMenuChoice(action: action)), in: actions.context)
    }
}

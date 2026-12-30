import AppKit
import Observation

/// The application's menu bar: Crest's commands in AppKit menus, laid out as
/// the core's `ShortcutMenu`s lay them out, which act on the key browser
/// window, around AppKit's own application, Edit, Window and Help menus. A
/// page's context menu stays its engine's own.
///
/// The menus show the commands the device offers, as the read model says: a
/// command whose feature neither the default engine nor an engine a page is
/// open on supports is hidden, and it appears once such a page opens. The page
/// a command acts on enables it through its own engine.
@MainActor
final class BrowserMacMenuBar: NSObject, NSMenuDelegate, NSMenuItemValidation {
    // MARK: - Variables

    private unowned let shell: BrowserMacShell
    private let shortcuts: BrowserShortcutStore
    private let state: CoreState
    /// The bar installed, which knows an item pressed on the keyboard from one
    /// picked.
    private weak var bar: BrowserMacMainMenu?
    /// The Mac's own items that have their keys only while no command holds
    /// them.
    private var givingWayItems: [(shortcut: FixedShortcut, item: NSMenuItem)] = []
    /// Each command's item, whose chord and visibility follow the read model,
    /// with the title it was made with.
    private var commandItems: [(command: BrowserCommand, item: NSMenuItem, title: String)] = []
    /// The item of each of the application's own rows, whose visibility
    /// the core says as a menu opens.
    private var actionItems: [(action: AppMenuAction, item: NSMenuItem)] = []
    /// The menus that hold commands, whose separators follow what is offered.
    private var commandMenus: [NSMenu] = []
    /// The Page menu, which ends with a row for each engine the shown page
    /// can move to.
    private weak var pageMenu: NSMenu?
    /// The Page menu's engine rows as last built, with their separator.
    private var engineMoveItems: [NSMenuItem] = []
    /// View › Layout, which holds the layout editor's item.
    private let layoutMenu: BrowserMacLayoutMenu

    // MARK: - Initializers

    init(shell: BrowserMacShell, shortcuts: BrowserShortcutStore, state: CoreState) {
        self.shell = shell
        self.shortcuts = shortcuts
        self.state = state
        layoutMenu = BrowserMacLayoutMenu(shell: shell)
    }

    // MARK: - Actions - Installation

    /// Makes these menus the application's: the application menu, then the
    /// core's menus of Crest's commands in the core's order, with AppKit's
    /// Edit menu after File, then Window and Help. AppKit's own items join the
    /// core's menus where the Mac keeps them: whole-page translation leads
    /// Page, and full screen ends View.
    func install() {
        let bar = BrowserMacMainMenu()
        bar.shell = shell
        self.bar = bar
        applicationMenu(in: bar)
        for menu in ShortcutMenu.all {
            let items = submenu(String(localized: menu.title), in: bar)
            if menu == .page {
                applicationItem(.translatePage, in: items)
                pageMenu = items
            }
            commands(menu.groups, in: items)
            if menu == .view {
                if BrowserCommand.customizeLayout.isOffered(in: state) {
                    layoutMenu.install(
                        in: items, customize: commandItems.first { $0.command == .customizeLayout }?.item)
                }
                items.addItem(.separator())
                standard(
                    String(localized: "Enter Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), key: "f",
                    modifiers: [.command, .control], in: items)
            }
            if menu == .file { editMenu(in: bar) }
        }
        windowMenu(in: bar)
        let help = submenu(String(localized: "Help"), in: bar)
        applicationItem(.gettingStarted, in: help)
        NSApp.helpMenu = help
        NSApp.mainMenu = bar
        observeReadModel()
    }

    private func applicationMenu(in bar: NSMenu) {
        let app = submenu(ProductIdentity.name, in: bar)
        applicationItem(.about, in: app)
        // The App Store updates Sliccy Browser, and Sliccy lets agents in.
        #if !SLICCY
            applicationItem(.checkForUpdates, in: app)
        #endif
        app.addItem(.separator())
        applicationItem(.settings, in: app)
        #if !SLICCY
            applicationItem(.stopAllAgents, in: app)
        #endif
        NSApp.servicesMenu = submenu(String(localized: "Services"), in: app)
        app.addItem(.separator())
        givingWay(.hide, #selector(NSApplication.hide(_:)), in: app, target: NSApp)
        givingWay(.hideOthers, #selector(NSApplication.hideOtherApplications(_:)), in: app, target: NSApp)
        standard(
            String(localized: "Show All"), #selector(NSApplication.unhideAllApplications(_:)), in: app, target: NSApp)
        app.addItem(.separator())
        standard(String(localized: "Quit Crest"), #selector(quit(_:)), key: "q", in: app, target: self)
    }

    private func editMenu(in bar: BrowserMacMainMenu) {
        let edit = submenu(String(localized: "Edit"), in: bar)
        bar.editMenu = edit
        standard(String(localized: "Undo"), BrowserMacWindowUndo.undo, key: "z", in: edit, target: self)
        standard(
            String(localized: "Redo"), BrowserMacWindowUndo.redo, key: "z", modifiers: [.command, .shift], in: edit,
            target: self)
        edit.addItem(.separator())
        standard(String(localized: "Cut"), #selector(NSText.cut(_:)), key: "x", in: edit)
        standard(String(localized: "Copy"), #selector(NSText.copy(_:)), key: "c", in: edit)
        standard(String(localized: "Paste"), #selector(NSText.paste(_:)), key: "v", in: edit)
        let pasteAsPlainText = NSMenuItem(
            title: String(localized: "Paste and Match Style"), action: #selector(pasteAsPlainText(_:)),
            keyEquivalent: "v")
        pasteAsPlainText.show(symbol: "clipboard")
        pasteAsPlainText.target = self
        pasteAsPlainText.keyEquivalentModifierMask = [.command, .option, .shift]
        edit.addItem(pasteAsPlainText)
        // ⇧⌘V pastes without formatting too, the shortcut many people know for it.
        let alias = NSMenuItem(title: pasteAsPlainText.title, action: pasteAsPlainText.action, keyEquivalent: "v")
        alias.target = self
        alias.keyEquivalentModifierMask = [.command, .shift]
        bar.aliases.addItem(alias)
        standard(String(localized: "Delete"), #selector(NSText.delete(_:)), in: edit)
        standard(String(localized: "Select All"), #selector(NSText.selectAll(_:)), key: "a", in: edit)
        edit.addItem(.separator())
        textItems(in: edit)
    }

    private func windowMenu(in bar: NSMenu) {
        let window = submenu(String(localized: "Window"), in: bar)
        givingWay(.minimize, #selector(NSWindow.performMiniaturize(_:)), in: window)
        standard(String(localized: "Zoom"), #selector(NSWindow.performZoom(_:)), in: window)
        window.addItem(.separator())
        standard(
            String(localized: "Bring All to Front"), #selector(NSApplication.arrangeInFront(_:)), in: window,
            target: NSApp)
        NSApp.windowsMenu = window
    }

    // MARK: - Actions - Menus

    /// Brings `menu` up to date as it opens. AppKit asks for every menu again
    /// at each key a page lets go, ordinary typing included, to find an item
    /// with those keys. The items' keys, and which of them are hidden, already
    /// follow the read model, so matching a key asks the core and the page's
    /// engine nothing.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard bar?.isMatchingKeys != true else { return }
        if menu === pageMenu { refreshEngineMoves() }
        refreshBindings()
        refreshApplicationItems()
        refreshOffers()
        refreshTitles(in: menu)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if let command = item.representedObject as? BrowserCommand {
            let reading = shell.reading(of: command)
            item.state = reading?.isMarked == true ? .on : .off
            return reading?.canPerform == true
        }
        if let action = item.representedObject as? AppMenuAction {
            return shell.reading(of: action)?.canChoose == true
        }
        if item.action == #selector(pasteAsPlainText(_:)) {
            return BrowserPlainTextPaste(for: focusedResponder, validating: item) != nil
        }
        if item.action == BrowserMacWindowUndo.undo || item.action == BrowserMacWindowUndo.redo {
            return validateUndo(item)
        }
        return true
    }

    /// Edit › Undo or Redo as the window's own action names it when it comes
    /// first (see `BrowserMacWindowUndo`), and otherwise as the responder
    /// AppKit would send it to validates and names it.
    private func validateUndo(_ item: NSMenuItem) -> Bool {
        if let editor = layoutEditor {
            let redoes = item.action == BrowserMacWindowUndo.redo
            item.title = redoes ? String(localized: "Redo") : String(localized: "Undo")
            return redoes ? editor.canRedo : editor.canUndo
        }
        if let windowUndo = BrowserMacWindowUndo(item.action, in: NSApp.keyWindow) {
            item.title = windowUndo.title
            return true
        }
        item.title =
            item.action == BrowserMacWindowUndo.redo ? String(localized: "Redo") : String(localized: "Undo")
        guard let action = item.action, let target = NSApp.target(forAction: action, to: nil, from: item) else {
            return false
        }
        if let validating = target as? NSMenuItemValidation { return validating.validateMenuItem(item) }
        if let validating = target as? NSUserInterfaceValidations { return validating.validateUserInterfaceItem(item) }
        return true
    }

    /// The layout editor over the key browser window, whose own history
    /// Edit › Undo and Redo take while it shows.
    private var layoutEditor: BrowserLayoutEditorSession? {
        guard NSApp.keyWindow is BrowserMacWindow else { return nil }
        return shell.windows?.activeContext?.chrome.layoutEditor
    }

    /// The Quit menu item, which may ask the person first.
    @objc private func quit(_ item: NSMenuItem) {
        shell.confirmPersonsQuit()
    }

    @objc private func runCommand(_ item: NSMenuItem) {
        guard let command = item.representedObject as? BrowserCommand else { return }
        shell.perform(command, fromKeys: bar?.isMatchingKeys == true)
    }

    /// Edit › Undo: the window's own action when it comes first, and
    /// otherwise the focused responder's, as AppKit sends it.
    @objc private func undo(_ item: NSMenuItem) {
        undoOrRedo(item)
    }

    /// Edit › Redo, routed as Undo is.
    @objc private func redo(_ item: NSMenuItem) {
        undoOrRedo(item)
    }

    private func undoOrRedo(_ item: NSMenuItem) {
        if let editor = layoutEditor {
            if item.action == BrowserMacWindowUndo.redo { editor.redo() } else { editor.undo() }
        } else if let windowUndo = BrowserMacWindowUndo(item.action, in: NSApp.keyWindow) {
            windowUndo.perform()
        } else if let action = item.action {
            NSApp.sendAction(action, to: nil, from: item)
        }
    }

    /// Pastes as plain text into the focused field or page, whichever selector
    /// that responder takes.
    @objc private func pasteAsPlainText(_ item: NSMenuItem) {
        BrowserPlainTextPaste(for: focusedResponder)?.perform()
    }

    private var focusedResponder: NSResponder? {
        (NSApp.keyWindow ?? NSApp.mainWindow)?.firstResponder
    }

    @objc private func runApplicationAction(_ item: NSMenuItem) {
        guard let action = item.representedObject as? AppMenuAction else { return }
        shell.choose(action)
    }

    @objc private func movePage(_ item: NSMenuItem) {
        guard let engine = item.representedObject as? EngineKind else { return }
        shell.keyActions?.movePage(to: engine)
    }

    // MARK: - Actions - Read model

    /// Follows each command's chord and whether the device offers it.
    private func observeReadModel() {
        withObservationTracking {
            refreshBindings()
            refreshOffers()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeReadModel() }
        }
    }

    private func refreshBindings() {
        for (shortcut, item) in givingWayItems {
            let keys = shortcut.shortcut
            item.setKeys(keys.map { shortcuts.commands(assignedTo: $0).isEmpty } == true ? keys : nil)
        }
        for (command, item, _) in commandItems { item.setKeys(shortcuts.shortcut(for: command)) }
        refreshAlternates()
    }

    /// Folds each Option alternate into the item before it, as Clear All Tabs
    /// shows in place of Clear Other Tabs while Option is held. AppKit folds
    /// an item only while its keys are the other's with Option added, so one
    /// whose keys a person changed shows on its own.
    private func refreshAlternates() {
        for (command, item, _) in commandItems where command.isOptionAlternate {
            guard let menu = item.menu, menu.index(of: item) > 0 else { continue }
            let previous = menu.items[menu.index(of: item) - 1]
            let modifiers = previous.keyEquivalentModifierMask
            item.isAlternate =
                !item.keyEquivalent.isEmpty && item.keyEquivalent == previous.keyEquivalent
                && !modifiers.contains(.option) && item.keyEquivalentModifierMask == modifiers.union(.option)
        }
    }

    /// Ends the Page menu with a row for each registered engine the shown
    /// page is not on. Moving depends only on the engine being registered,
    /// so the rows are there before any page has opened on it.
    private func refreshEngineMoves() {
        guard let pageMenu else { return }
        for item in engineMoveItems { pageMenu.removeItem(item) }
        engineMoveItems = []
        let engines = shell.keyActions?.pageEngineMoves ?? []
        guard !engines.isEmpty else { return }
        engineMoveItems.append(.separator())
        for engine in engines {
            let item = NSMenuItem(
                title: String(localized: "Open Page in \(String(localized: engine.title))"),
                action: #selector(movePage(_:)), keyEquivalent: "")
            item.show(symbol: "arrow.triangle.swap")
            item.target = self
            item.representedObject = engine
            engineMoveItems.append(item)
        }
        for item in engineMoveItems { pageMenu.addItem(item) }
    }

    /// Names each command in `menu` as the key window calls it now, such as
    /// Reader's Show or Hide, and otherwise as its item was made.
    private func refreshTitles(in menu: NSMenu) {
        for (command, item, title) in commandItems where item.menu === menu {
            item.title = shell.keyActions?.reading(of: command)?.title ?? title
        }
    }

    /// Hides each of the application's own rows the device does not offer, as
    /// a menu opens. What the page in front says decides it too, so it isn't
    /// followed the way the commands' bindings are.
    private func refreshApplicationItems() {
        let offered = shell.appMenuReadings.map(\.action)
        guard !offered.isEmpty else { return }
        for (action, item) in actionItems { item.isHidden = !offered.contains(action) }
    }

    /// Hides each command the device does not offer, which also takes its
    /// chord out of key equivalent matching, then each separator left leading
    /// a menu, following another or ending it.
    private func refreshOffers() {
        for (command, item, _) in commandItems {
            item.isHidden = !command.isOffered(in: state)
        }
        for menu in commandMenus {
            var lastShown: NSMenuItem?
            for item in menu.items {
                if item.isSeparatorItem { item.isHidden = lastShown?.isSeparatorItem ?? true }
                if !item.isHidden { lastShown = item }
            }
            if let lastShown, lastShown.isSeparatorItem { lastShown.isHidden = true }
        }
    }

    // MARK: - Actions - Items

    /// Adds an item for each command of `groups`, with a separator between
    /// one group and the next.
    private func commands(_ groups: [[BrowserCommand]], in menu: NSMenu) {
        for (index, group) in groups.enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            for command in group { self.command(command, in: menu) }
        }
    }

    /// Adds an item for `command`, named `title` or as the command names
    /// itself in menus.
    private func command(_ command: BrowserCommand, titled title: String? = nil, in menu: NSMenu) {
        if !commandMenus.contains(where: { $0 === menu }) { commandMenus.append(menu) }
        let title = title ?? String(localized: command.menuTitle ?? command.title)
        let item = NSMenuItem(title: title, action: #selector(runCommand(_:)), keyEquivalent: "")
        item.show(symbol: command.symbol)
        item.target = self
        item.representedObject = command
        menu.addItem(item)
        commandItems.append((command, item, title))
    }

    /// Adds an item for the application's own row `action`.
    private func applicationItem(_ action: AppMenuAction, in menu: NSMenu) {
        let item = NSMenuItem(
            title: String(localized: action.label.text), action: #selector(runApplicationAction(_:)), keyEquivalent: "")
        item.setKeys(action.keys.map { BrowserShortcut($0) })
        item.show(symbol: action.symbol)
        item.target = self
        item.representedObject = action
        menu.addItem(item)
        actionItems.append((action, item))
    }

    /// The Edit menu's text submenus, which AppKit's responder chain answers
    /// for the field or page that has focus. Find and finding again use Crest's
    /// own find bar; the rest act on a text view's own find.
    private func textItems(in edit: NSMenu) {
        let find = submenu(String(localized: "Find"), in: edit)
        command(.findInPage, titled: String(localized: "Find…"), in: find)
        command(.findNext, in: find)
        command(.findPrevious, in: find)
        // Command-E archives a tab in Crest, so the selection has no chord.
        textFinder(String(localized: "Use Selection for Find"), .setSearchString, in: find)
        standard(
            String(localized: "Jump to Selection"), #selector(NSResponder.centerSelectionInVisibleArea(_:)), key: "j",
            in: find)

        let spelling = submenu(String(localized: "Spelling and Grammar"), in: edit)
        standard(
            String(localized: "Show Spelling and Grammar"), #selector(NSText.showGuessPanel(_:)), key: ":",
            in: spelling)
        standard(String(localized: "Check Document Now"), #selector(NSText.checkSpelling(_:)), key: ";", in: spelling)
        spelling.addItem(.separator())
        standard(
            String(localized: "Check Spelling While Typing"), #selector(NSTextView.toggleContinuousSpellChecking(_:)),
            in: spelling)
        standard(
            String(localized: "Check Grammar With Spelling"), #selector(NSTextView.toggleGrammarChecking(_:)),
            in: spelling)
        standard(
            String(localized: "Correct Spelling Automatically"),
            #selector(NSTextView.toggleAutomaticSpellingCorrection(_:)), in: spelling)

        let substitutions = submenu(String(localized: "Substitutions"), in: edit)
        standard(
            String(localized: "Show Substitutions"), #selector(NSTextView.orderFrontSubstitutionsPanel(_:)),
            in: substitutions)
        substitutions.addItem(.separator())
        standard(
            String(localized: "Smart Copy/Paste"), #selector(NSTextView.toggleSmartInsertDelete(_:)), in: substitutions)
        standard(
            String(localized: "Smart Quotes"), #selector(NSTextView.toggleAutomaticQuoteSubstitution(_:)),
            in: substitutions)
        standard(
            String(localized: "Smart Dashes"), #selector(NSTextView.toggleAutomaticDashSubstitution(_:)),
            in: substitutions)
        standard(
            String(localized: "Smart Links"), #selector(NSTextView.toggleAutomaticLinkDetection(_:)), in: substitutions)
        standard(
            String(localized: "Data Detectors"), #selector(NSTextView.toggleAutomaticDataDetection(_:)),
            in: substitutions)
        standard(
            String(localized: "Text Replacement"), #selector(NSTextView.toggleAutomaticTextReplacement(_:)),
            in: substitutions)

        let transformations = submenu(String(localized: "Transformations"), in: edit)
        standard(String(localized: "Make Upper Case"), #selector(NSResponder.uppercaseWord(_:)), in: transformations)
        standard(String(localized: "Make Lower Case"), #selector(NSResponder.lowercaseWord(_:)), in: transformations)
        standard(String(localized: "Capitalize"), #selector(NSResponder.capitalizeWord(_:)), in: transformations)

        let speech = submenu(String(localized: "Speech"), in: edit)
        standard(String(localized: "Start Speaking"), #selector(NSTextView.startSpeaking(_:)), in: speech)
        standard(String(localized: "Stop Speaking"), #selector(NSTextView.stopSpeaking(_:)), in: speech)
    }

    /// Adds an item that asks the focused text view's own find for `action`.
    private func textFinder(
        _ title: String, _ action: NSTextFinder.Action, key: String = "", modifiers: NSEvent.ModifierFlags = .command,
        in menu: NSMenu
    ) {
        standard(title, #selector(NSResponder.performTextFinderAction(_:)), key: key, modifiers: modifiers, in: menu)
        menu.items.last?.tag = action.rawValue
    }

    private func submenu(_ title: String, in parent: NSMenu) -> NSMenu {
        let menu = NSMenu(title: title)
        menu.delegate = self
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        parent.addItem(item)
        return menu
    }

    /// Adds the item of keys the Mac gives to a command a person chose them
    /// for.
    private func givingWay(_ shortcut: FixedShortcut, _ action: Selector, in menu: NSMenu, target: AnyObject? = nil) {
        let item = standard(String(localized: shortcut.title), action, in: menu, target: target)
        givingWayItems.append((shortcut, item))
    }

    /// Adds an item AppKit's responder chain answers, or `target` when given.
    @discardableResult
    private func standard(
        _ title: String, _ action: Selector, key: String = "", modifiers: NSEvent.ModifierFlags = .command,
        in menu: NSMenu, target: AnyObject? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target
        item.keyEquivalentModifierMask = modifiers
        menu.addItem(item)
        return item
    }
}

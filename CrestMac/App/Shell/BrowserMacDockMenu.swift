import AppKit

/// The Dock icon's menu, as the core answers it: Crest's window commands,
/// then the Spaces a window can show, each drawn as the Space switcher draws
/// it and checked when the frontmost window shows it. macOS adds the window
/// list and its own items around it.
///
/// A command runs as the menu bar runs it, from the window the core names. A
/// Space shows in that window, which is never a private one, or opens a
/// window on itself when the core names none; a locked Space shows locked
/// there, where the person unlocks it as they would anywhere else.
@MainActor
final class BrowserMacDockMenu: NSObject {
    // MARK: - Types

    /// A command chosen from the menu, and the window it acts from.
    private struct CommandChoice {
        let command: DockMenuCommand
        let windowID: UUID?
    }

    /// A Space chosen from the menu, and the window it shows in.
    private struct SpaceChoice {
        let space: DockMenuSpace
        let windowID: UUID?
    }

    // MARK: - Static Variables

    /// The pause before each Space's icon the launch draws for the menu, which
    /// leaves the frames between them free.
    private static let iconPreparationPause: Duration = .milliseconds(50)
    /// How long the Quick Window the shortcut opened waits for Crest to come
    /// forward before it no longer takes the key back.
    private static let activationPatience: Duration = .milliseconds(1500)
    /// The pointer presses with which a person chooses a window or acts in
    /// one, which end a Quick Window's claim on the key before they act.
    private static let pointerPresses: NSEvent.EventTypeMask = [
        .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
    ]

    // MARK: - Variables

    private unowned let application: BrowserMacApplication
    private unowned let windows: BrowserMacWindows
    /// The Quick Window the shortcut opened, which takes the key back as
    /// Crest comes forward until `deadline`.
    private var pendingKey: (windowID: UUID, deadline: ContinuousClock.Instant)?
    /// Hear Crest come forward or go to the background, and a window become
    /// key.
    private var keyObservers: [any NSObjectProtocol] = []
    /// Sees the person's own presses while a Quick Window claims the key.
    private var inputMonitor: Any?

    // MARK: - Initializers

    init(application: BrowserMacApplication, windows: BrowserMacWindows) {
        self.application = application
        self.windows = windows
    }

    // MARK: - Actions - Menu

    /// The menu the Dock shows now, or nil when the core cannot answer.
    func menu() -> NSMenu? {
        guard let content = try? application.browser.core.query(DockMenu(windowIDs: application.stackedWindowIDs))
        else {
            return nil
        }
        let menu = NSMenu()
        for command in content.commands {
            let item = NSMenuItem(
                title: String(localized: command.title), action: #selector(runCommand(_:)), keyEquivalent: "")
            item.image = NSImage(systemSymbolName: command.command.symbol, accessibilityDescription: nil)
            item.representedObject = CommandChoice(command: command, windowID: content.windowID)
            item.target = self
            menu.addItem(item)
        }
        if !content.spaces.isEmpty { menu.addItem(.separator()) }
        for space in content.spaces {
            let item = NSMenuItem(title: space.name, action: #selector(showSpace(_:)), keyEquivalent: "")
            item.image = BrowserSpaceSymbolArtworkRenderer.shared.menuImage(for: BrowserSpaceIdentity(dockSpace: space))
            item.state = space.isShown ? .on : .off
            item.representedObject = SpaceChoice(space: space, windowID: content.windowID)
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    /// Draws each Space's icon for the menu ahead of time, one at a time as
    /// the launch goes on, so no frame waits on more than one. macOS builds
    /// this menu when it first saves the windows' state, which the first drag
    /// can set off, and drawing every Space's icon then held the main thread
    /// for a tenth of a second in the middle of that drag.
    func prepareSpaceIcons() {
        guard let content = try? application.browser.core.query(DockMenu(windowIDs: application.stackedWindowIDs))
        else { return }
        let spaces = content.spaces.map { BrowserSpaceIdentity(dockSpace: $0) }
        Task {
            for space in spaces {
                try? await Task.sleep(for: Self.iconPreparationPause)
                _ = BrowserSpaceSymbolArtworkRenderer.shared.menuImage(for: space)
            }
        }
    }

    /// Opens a blank Quick Window in the Space of the window the core names
    /// now, as the menu's New Quick Window does, but over the window the
    /// person is in in `source`, the app in front. Crest comes forward once
    /// the Quick Window is key, so only the Quick Window comes forward with
    /// it. Should macOS hand the key to another of Crest's windows as Crest
    /// comes forward, the Quick Window takes it back, so what the person types
    /// next goes to its address field.
    func openQuickWindow(over source: BrowserQuickWindowSourceApp?) {
        let content = try? application.browser.core.query(DockMenu(windowIDs: application.stackedWindowIDs))
        let windowID = actions(from: content?.windowID).openQuickWindow(over: source)
        NSApp.activate(ignoringOtherApps: true)
        if let windowID { keepKey(for: windowID) }
    }

    /// Makes the Quick Window `windowID` key again once Crest is active, if
    /// macOS handed the key to another of Crest's windows as Crest came
    /// forward, until `activationPatience` has passed. The claim ends early
    /// when Crest goes to the background again, and at the person's own
    /// press, before it acts, so a window they choose keeps the key.
    private func keepKey(for windowID: UUID) {
        pendingKey = (windowID, .now + Self.activationPatience)
        observeKeyChanges()
        if inputMonitor == nil {
            inputMonitor = NSEvent.addLocalMonitorForEvents(matching: Self.pointerPresses.union(.keyDown)) {
                [weak self] event in
                self?.endKeyClaim(before: event)
                return event
            }
        }
        reassertKey()
    }

    /// Ends the claim before `event` acts when it is the person's own choice:
    /// a click or a Command shortcut anywhere, or any key the Quick Window
    /// gets, such as the Return that shows a tab from its palette in a
    /// browser window. A key another window gets leaves the claim, as that
    /// window has the key only because macOS handed it over.
    private func endKeyClaim(before event: NSEvent) {
        guard let pending = pendingKey else { return }
        if event.type != .keyDown || event.modifierFlags.contains(.command)
            || windows.quickWindow(pending.windowID)?.isKeyWindow == true
        {
            dropKeyClaim()
        }
    }

    /// Starts hearing Crest come forward or go to the background, and a window
    /// become key, which each move the claim on.
    private func observeKeyChanges() {
        guard keyObservers.isEmpty else { return }
        let center = NotificationCenter.default
        keyObservers = [
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: NSApp, queue: .main) {
                [weak self] _ in
                // After the turn that makes Crest active, in which macOS
                // chooses its key window.
                DispatchQueue.main.async { self?.reassertKey() }
            },
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: NSApp, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.dropKeyClaim() }
            },
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.reassertKey() }
            },
        ]
    }

    /// Gives the Quick Window the shortcut opened the key back, while Crest is
    /// active and its claim stands.
    private func reassertKey() {
        guard let pending = pendingKey else { return }
        guard ContinuousClock.now < pending.deadline, let window = windows.quickWindow(pending.windowID),
            window.isVisible
        else {
            dropKeyClaim()
            return
        }
        guard NSApp.isActive, !window.isKeyWindow else { return }
        DiagnosticLog.windows.notice("The Quick Window the shortcut opened takes the key back from another window")
        window.makeKeyAndOrderFront(nil)
    }

    /// Ends the Quick Window's claim on the key.
    private func dropKeyClaim() {
        pendingKey = nil
        if let inputMonitor { NSEvent.removeMonitor(inputMonitor) }
        inputMonitor = nil
    }

    // MARK: - Actions - Choices

    @objc private func runCommand(_ item: NSMenuItem) {
        guard let choice = item.representedObject as? CommandChoice else { return }
        NSApp.activate()
        actions(from: choice.windowID).perform(choice.command.command)
    }

    @objc private func showSpace(_ item: NSMenuItem) {
        guard let choice = item.representedObject as? SpaceChoice else { return }
        NSApp.activate()
        if let windowID = choice.windowID, let model = application.windowCoordinator.existingModel(for: windowID) {
            actions(from: windowID).selectSpace(choice.space.spaceID)
            if let window = model.window {
                if window.isMiniaturized { window.deminiaturize(nil) }
                window.makeKeyAndOrderFront(nil)
            }
            return
        }
        // No window can show the Space, so the person asked for one.
        let request = BrowserMacWindowRequest.normal(sourceWindowID: nil)
        guard let model = application.windowCoordinator.model(for: request) else { return }
        model.browser.selectSpace(choice.space.spaceID)
        windows.open(request, activation: .key)
    }

    /// The menu bar's commands as they run in the window `windowID`, or as
    /// they run with no window focused when it is nil.
    private func actions(from windowID: UUID?) -> BrowserCommandActions {
        if let windowID, let model = application.windowCoordinator.existingModel(for: windowID) {
            return BrowserCommandActions(
                browser: model.browser, pages: model.pages, chrome: model.chrome, windows: windows,
                spaceAccess: application.spaceAccess, targetWindowID: windowID)
        }
        return BrowserCommandActions(
            browser: application.browser, pages: application.pages, chrome: application.chrome, windows: windows,
            spaceAccess: application.spaceAccess)
    }
}

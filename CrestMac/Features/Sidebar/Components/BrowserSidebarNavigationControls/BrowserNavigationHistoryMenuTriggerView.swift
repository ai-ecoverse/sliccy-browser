import AppKit

/// Answers a history control's secondary clicks, and a press held on it, with
/// the control's history as an AppKit menu, built from the history at the
/// moment it opens. The SwiftUI button underneath keeps its ordinary primary
/// click.
///
/// The menu is AppKit's alone, so nothing SwiftUI renders while it is open
/// reaches it. A SwiftUI context menu is rebuilt with its control: the
/// chevron's hover highlight changing as the pointer moved into the menu
/// replaced every item of the open menu, and AppKit laid the whole menu out
/// again for each replacement, holding the main thread for seconds.
@MainActor
final class BrowserNavigationHistoryMenuTriggerView: NSView {
    // MARK: - Static Variables

    /// How many times the primary button was pressed in this login session.
    private static var primaryPresses: UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
    }

    // MARK: - Variables

    /// The entries the menu lists, nearest first, read when it opens.
    var items: () -> [BrowserNavigationHistoryItem] = { [] }
    var emptyTitle: LocalizedStringResource = ""
    var choose: (BrowserNavigationHistoryItem) -> Void = { _ in }
    var showFullHistory: () -> Void = {}
    /// The commands of the window the control is in, or nil where they leave
    /// it alone, as in a Quick Window or on another Space's card.
    var windowCommands: BrowserWindowCommands?

    /// The primary press the control took last, by its event's number, so one
    /// press is timed once.
    private var pressNumber: Int?
    /// How many primary presses there had been, that one included, so another
    /// since then tells that it was let go.
    private var pressCount: UInt32 = 0
    /// Runs while that press may still be held long enough to open the menu.
    private var holdTimer: Timer?

    /// The keys that show the full history as the menu's row does: Show
    /// History's, which put the History away while it shows.
    private var fullHistoryKeys: BrowserShortcut? {
        guard let windowCommands, !windowCommands.actions.showsUtility(.history) else { return nil }
        return windowCommands.menuKeys(of: .showHistory)
    }

    // MARK: - Actions - Mouse

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent, let hit = super.hitTest(point) else { return nil }
        if Self.isSecondary(event) { return hit }
        if event.type == .leftMouseDown { timeHold(of: event) }
        return nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { endHold() }
    }

    override func rightMouseDown(with event: NSEvent) {
        NSMenu.popUpContextMenu(makeMenu(), with: event, for: self)
    }

    override func mouseDown(with event: NSEvent) {
        guard event.modifierFlags.contains(.control) else {
            super.mouseDown(with: event)
            return
        }
        NSMenu.popUpContextMenu(makeMenu(), with: event, for: self)
    }

    private static func isSecondary(_ event: NSEvent) -> Bool {
        switch event.type {
        case .rightMouseDown, .rightMouseUp, .rightMouseDragged:
            true
        case .leftMouseDown, .leftMouseUp:
            event.modifierFlags.contains(.control)
        default:
            false
        }
    }

    // MARK: - Actions - Hold

    /// Waits for `press`, which the button underneath takes, to be held as
    /// long as a long press.
    private func timeHold(of press: NSEvent) {
        guard press.eventNumber != pressNumber else { return }
        endHold()
        pressNumber = press.eventNumber
        pressCount = Self.primaryPresses
        let timer = Timer(timeInterval: CrestMotion.longPressRecognitionDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.holdElapsed() }
        }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    private func endHold() {
        holdTimer?.invalidate()
        holdTimer = nil
    }

    /// Opens the menu below the control if the press still rests on it and
    /// there are pages to list.
    private func holdElapsed() {
        endHold()
        guard let window, NSEvent.pressedMouseButtons & 1 != 0, Self.primaryPresses == pressCount,
            bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)), !items().isEmpty
        else { return }
        cancelPress(in: window)
        presentMenuBelowControl()
    }

    /// Ends the button's press as one let go away from it, which does nothing,
    /// since the menu takes the release.
    private func cancelPress(in window: NSWindow) {
        let away = NSPoint(x: -window.frame.width, y: -window.frame.height)
        for type in [NSEvent.EventType.leftMouseDragged, .leftMouseUp] {
            guard
                let event = NSEvent.mouseEvent(
                    with: type, location: away, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: pressNumber ?? 0, clickCount: 1,
                    pressure: 0)
            else { continue }
            window.sendEvent(event)
        }
    }

    // MARK: - Actions - Menu

    /// Opens the menu below the control, for a held press and for an
    /// accessibility client's Show Menu, which comes with no pointer to place
    /// it at.
    func presentMenuBelowControl() {
        let below = NSPoint(x: bounds.minX, y: isFlipped ? bounds.maxY : bounds.minY)
        makeMenu().popUp(positioning: nil, at: below, in: self)
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let entries = items()
        if entries.isEmpty {
            let empty = NSMenuItem(title: String(localized: emptyTitle), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for entry in entries {
            let item = NSMenuItem(title: entry.title, action: #selector(chooseEntry(_:)), keyEquivalent: "")
            item.target = self
            item.show(symbol: "globe")
            item.toolTip = entry.url.absoluteString
            item.representedObject = entry
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let fullHistory = NSMenuItem(
            title: String(localized: "Show Full History"), action: #selector(showHistory(_:)), keyEquivalent: "")
        fullHistory.target = self
        fullHistory.setKeys(fullHistoryKeys)
        fullHistory.show(symbol: BrowserCommand.showHistory.symbol)
        menu.addItem(fullHistory)
        return menu
    }

    @objc private func chooseEntry(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? BrowserNavigationHistoryItem else { return }
        choose(entry)
    }

    @objc private func showHistory(_ sender: NSMenuItem) {
        showFullHistory()
    }
}

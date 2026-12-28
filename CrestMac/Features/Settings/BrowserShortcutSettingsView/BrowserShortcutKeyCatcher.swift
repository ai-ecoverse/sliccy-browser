import AppKit
import SwiftUI

/// Takes every combination pressed in the window, before the menus and the
/// page can act on it, for as long as it is in place. It draws nothing: the
/// control it stands behind says that it waits.
///
/// Escape alone ends the wait, as does moving the keyboard elsewhere or, where
/// it stands behind one control, pressing anything but that control. Delete
/// alone clears what the keys are for, where that can be cleared.
struct BrowserShortcutKeyCatcher: NSViewRepresentable {
    // MARK: - Variables

    /// Takes the combination, or nil for a key that could not be read.
    let receive: (BrowserShortcut?) -> Void
    let clear: (() -> Void)?
    let end: () -> Void
    var endsWhenPressedOutside = false

    // MARK: - Actions - View

    func makeNSView(context: Context) -> BrowserShortcutKeyCatcherView {
        let view = BrowserShortcutKeyCatcherView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: BrowserShortcutKeyCatcherView, context: Context) {
        view.receive = receive
        view.clear = clear
        view.end = end
        view.endsWhenPressedOutside = endsWhenPressedOutside
    }

    static func dismantleNSView(_ view: BrowserShortcutKeyCatcherView, coordinator: ()) {
        view.stop()
    }
}

@MainActor
final class BrowserShortcutKeyCatcherView: NSView {
    // MARK: - Variables

    var receive: ((BrowserShortcut?) -> Void)?
    var clear: (() -> Void)?
    var end: (() -> Void)?
    var endsWhenPressedOutside = false

    private var eventMonitor: Any?

    override var acceptsFirstResponder: Bool { true }

    // MARK: - Initializers

    isolated deinit {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
    }

    // MARK: - Actions - View

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return stop() }
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            guard event.type == .keyDown else {
                self.press(event)
                return event
            }
            guard self.window?.isKeyWindow == true else { return event }
            self.handle(event)
            return nil
        }
        // The keyboard moves once the press that began this has ended.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.eventMonitor != nil else { return }
            self.window?.makeFirstResponder(self)
        }
    }

    override func resignFirstResponder() -> Bool {
        let resigns = super.resignFirstResponder()
        // The view may be on its way out of a view update already.
        if resigns { DispatchQueue.main.async { [weak self] in self?.end?() } }
        return resigns
    }

    // MARK: - Actions - Keys

    /// Stops taking keys, for a view about to go.
    func stop() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        receive = nil
        clear = nil
        end = nil
    }

    /// Ends the wait for a press outside the control, whose own press the
    /// control answers itself.
    private func press(_ event: NSEvent) {
        guard endsWhenPressedOutside else { return }
        if event.window == window, bounds.contains(convert(event.locationInWindow, from: nil)) { return }
        end?()
    }

    private func handle(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        let shortcut = BrowserShortcut(event: event)
        if shortcut == Self.escape {
            end?()
        } else if let clear, let shortcut, Self.deletes.contains(shortcut) {
            clear()
        } else {
            receive?(shortcut)
        }
    }

    private static let escape = BrowserShortcut(key: .special(.escape), modifiers: [])
    private static let deletes = [
        BrowserShortcut(key: .special(.delete), modifiers: []),
        BrowserShortcut(key: .special(.forwardDelete), modifiers: []),
    ]
}

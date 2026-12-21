import AppKit

/// Takes the keys from the page while the Space manager shows, so typing
/// never reaches the page it covers, and on Escape closes what the Space
/// manager opened last.
///
/// A field that has the keys, such as a Space's name in its settings, keeps
/// its own Escape. The page takes the keys back as the Space manager goes.
@MainActor
final class BrowserSpaceManagerKeysView: NSView {
    // MARK: - Variables

    var close: () -> Void = {}
    private var monitor: Any?
    /// What had the keys as the Space manager opened.
    private weak var previousResponder: NSResponder?

    // MARK: - Actions - Hits

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: - Actions - Keys

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, monitor == nil else { return }
        previousResponder = window.firstResponder
        window.makeFirstResponder(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard BrowserShortcutHardwareKeyCode(rawValue: event.keyCode) == .escape else { return event }
            let closes = MainActor.assumeIsolated {
                guard let self, let window = self.window, event.window === window,
                    !(window.firstResponder is NSText)
                else { return false }
                self.close()
                return true
            }
            return closes ? nil : event
        }
    }

    /// Gives the keys back to what had them, once the Space manager goes.
    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let window, let previousResponder, window.firstResponder === window {
            window.makeFirstResponder(previousResponder)
        }
    }
}

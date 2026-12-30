import AppKit

/// Closes a palette grown out of an address field before AppKit looks for the
/// view under a press beside it. The view a press goes to keeps the drags and
/// the release that follow, so only a press a page takes itself can click,
/// drag or select there. A press on anything else only closes the palette.
///
/// The press then goes round again rather than on from here. A monitor that
/// heard it while the palette was open left it to the palette, as Split View's
/// does, which selects the card under the pointer.
@MainActor
final class BrowserPalettePressLanding {
    // MARK: - Variables

    private var monitor: Any?

    // MARK: - Actions - Watching

    /// Has a press on `ground`, the space around the palette, call `leave`
    /// first, while `isOpen` says the page shows in plain sight around it.
    /// `leave` closes the palette at once. Ends with a ground that stands in
    /// no window.
    func watch(_ ground: NSView, isOpen: @escaping @MainActor () -> Bool, leave: @escaping @MainActor () -> Void) {
        stop()
        guard ground.window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak ground] event in
            guard let ground, let window = ground.window, event.window === window, window.isKeyWindow, isOpen(),
                Self.view(under: event, in: window) === ground
            else { return event }
            leave()
            // The page takes no input until the window's views know the palette
            // has left, which they otherwise do only after this press.
            window.layoutIfNeeded()
            if let page = BrowserWebHostView.host(ofPageContent: Self.view(under: event, in: window)) {
                (window as? BrowserMacWindow)?.topAddressEditor = nil
                page.takeFocusFromPress()
                NSApp.postEvent(event, atStart: true)
            }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private static func view(under event: NSEvent, in window: NSWindow) -> NSView? {
        guard let content = window.contentView else { return nil }
        return content.hitTest(
            content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)
    }
}

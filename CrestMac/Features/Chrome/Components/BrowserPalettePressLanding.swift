import AppKit
import QuartzCore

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
    // MARK: - Static Variables

    /// The middle one of the mouse's buttons, as events number them.
    private static let middleButton = 2
    /// How long a press on a page waits for the page to take it, at most.
    private static let longestWait: CFTimeInterval = 0.1
    /// How long one turn of the run loop waits for something to do.
    private static let turn: CFTimeInterval = 0.01
    /// Listens for a press on its way round again.
    private static var returnMonitor: Any?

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
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak ground] event in
            guard Self.isClick(event), let ground, let window = ground.window, event.window === window,
                window.isKeyWindow, isOpen(),
                Self.view(under: event, in: window) === ground
            else { return event }
            leave()
            // The page takes no input until the window's views know the palette
            // has left, which they otherwise do only after this press.
            window.layoutIfNeeded()
            // Before macOS 26 they learn it only as the run loop turns, which
            // takes no other event meanwhile.
            var page = Self.page(under: event, in: window)
            let limit = CACurrentMediaTime() + Self.longestWait
            while page == nil, CACurrentMediaTime() < limit,
                BrowserWebHostView.isDrawn(at: event.locationInWindow, in: window)
            {
                CFRunLoopRunInMode(.defaultMode, Self.turn, true)
                page = Self.page(under: event, in: window)
            }
            if page != nil { Self.sendAgain(event, to: window) }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// Has `event`, a press on a page, go round again, and lets the page take
    /// the keyboard from it as it comes back. SwiftUI may draw the page and the
    /// leaving palette again in between, and either keeps the page from it.
    private static func sendAgain(_ event: NSEvent, to window: NSWindow) {
        stopAwaitingReturn()
        returnMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak window] press in
            stopAwaitingReturn()
            guard let window, press.window === window else { return press }
            if let window = window as? BrowserMacWindow {
                window.topAddressEditor = nil
                window.commandPaletteCard = nil
            }
            page(under: press, in: window)?.takeFocusFromPress()
            return press
        }
        NSApp.postEvent(event, atStart: true)
    }

    private static func stopAwaitingReturn() {
        if let returnMonitor { NSEvent.removeMonitor(returnMonitor) }
        returnMonitor = nil
    }

    /// Whether `event` presses the left, right or middle button, rather than
    /// one of the buttons on a mouse's side.
    private static func isClick(_ event: NSEvent) -> Bool {
        event.type != .otherMouseDown || event.buttonNumber == middleButton
    }

    /// The page that takes `event`, if one lies under it.
    private static func page(under event: NSEvent, in window: NSWindow) -> BrowserWebHostView? {
        BrowserWebHostView.host(ofPageContent: view(under: event, in: window))
    }

    private static func view(under event: NSEvent, in window: NSWindow) -> NSView? {
        guard let content = window.contentView else { return nil }
        return content.hitTest(
            content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)
    }
}

import AppKit

/// Brings a strip of Spaces to rest before AppKit looks for the view under a
/// press on it. The view a press goes to keeps the drags and the release that
/// follow, so only a press a page takes itself can click, drag or select there.
@MainActor
final class SpacePagerPressLanding {
    // MARK: - Variables

    private var monitor: Any?

    // MARK: - Actions - Watching

    /// Has a press on `pager` in its window call `finish` first, while
    /// `isLanding` says the page it goes to has yet to take the pointer. Ends
    /// with a pager that stands in no window.
    func watch(_ pager: NSView, isLanding: @escaping @MainActor () -> Bool, finish: @escaping @MainActor () -> Void) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard pager.window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak pager] event in
            guard let pager, isLanding(), let window = pager.window, event.window === window,
                let content = window.contentView,
                content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)
                    === pager
            else { return event }
            finish()
            // A page takes input once the window's views show its Space
            // selected, which they otherwise do only after this press.
            window.layoutIfNeeded()
            return event
        }
    }
}

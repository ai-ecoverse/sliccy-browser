import AppKit

/// Hands the Space manager's board every sideways scroll over it: a
/// trackpad's swipe and its momentum, a mouse's sideways wheel, or its wheel
/// with Shift held. The board's scroll view would never see most of them: a
/// card's list takes a sideways scroll without passing it on. A swipe goes to
/// the board whole once it starts sideways, its momentum too, so the board
/// glides and settles as a scroll view does. An up or down scroll stays with
/// the card's list under the pointer.
@MainActor
final class BrowserSpaceBoardWheel {
    // MARK: - Variables

    /// The board's scroll view, which takes the sideways scrolls.
    private weak var scrollView: NSScrollView?
    /// Whether sideways scrolls move the board now.
    var isEnabled: () -> Bool = { true }
    private var monitor: Any?
    /// Whether the swipe under way goes to the board, once its first step
    /// that moves at all says which way it goes.
    private var routesSwipe: Bool?

    // MARK: - Initializers

    init(scrollView: NSScrollView) {
        self.scrollView = scrollView
    }

    // MARK: - Actions - Watching

    /// Starts handing the board sideways scrolls in its window.
    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handle(event) ?? event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        routesSwipe = nil
    }

    /// Hands a sideways scroll over the board to it, and lets every other one
    /// go on.
    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let scrollView, let window = scrollView.window, event.window === window else { return event }
        let isSwipe = !event.phase.isEmpty || !event.momentumPhase.isEmpty
        if isSwipe {
            if event.phase.contains(.mayBegin) || event.phase.contains(.began) { routesSwipe = nil }
            let moves = event.scrollingDeltaX != 0 || event.scrollingDeltaY != 0
            if routesSwipe == nil, moves, event.momentumPhase.isEmpty {
                routesSwipe = isEnabled() && isOver(scrollView, event) && isSideways(event)
            }
            guard routesSwipe == true else { return event }
        } else {
            guard isEnabled(), isOver(scrollView, event), isSideways(event) else { return event }
        }
        scrollView.scrollWheel(with: event)
        return nil
    }

    /// Whether `event` is over the board.
    private func isOver(_ scrollView: NSScrollView, _ event: NSEvent) -> Bool {
        !scrollView.isHiddenOrHasHiddenAncestor
            && scrollView.bounds.contains(scrollView.convert(event.locationInWindow, from: nil))
    }

    private func isSideways(_ event: NSEvent) -> Bool {
        abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
    }
}

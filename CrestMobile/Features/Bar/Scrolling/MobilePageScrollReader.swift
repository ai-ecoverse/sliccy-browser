import UIKit

/// Follows how a page scrolls and says when its bar is to leave or return.
/// Only that leaves it, so nothing redraws while the page scrolls. The scroll
/// view's delegate stays WebKit's.
@MainActor
final class MobilePageScrollReader: NSObject {
    // MARK: - Static Variables

    /// How long a page stays where it is before it counts as at rest.
    private static let restDelay = Duration.milliseconds(120)

    // MARK: - Variables

    private weak var scrollView: UIScrollView?
    private var run = MobileBarScrollRun()
    private var setHidden: ((Bool) -> Void)?
    private var offsetObservation: NSKeyValueObservation?
    private var rest: Task<Void, Never>?

    /// Whether a finger moves the page, or the throw it left it with does. A
    /// page that scrolls itself has neither.
    private var isMovedByFinger: Bool {
        guard let scrollView else { return false }
        return scrollView.isDragging || scrollView.isDecelerating
    }

    /// Whether the page is being pinched, which moves it without scrolling it.
    private var isPinched: Bool {
        guard let scrollView else { return false }
        return scrollView.isZooming || scrollView.isZoomBouncing
    }

    /// Whether a hardware keyboard's focus is on something beside the page,
    /// such as a button of its bar.
    var keyboardFocusIsBesidePage: Bool {
        guard let scrollView, let focused = scrollView.window?.windowScene?.focusSystem?.focusedItem
        else { return false }
        return !scrollView.contains(focused)
    }

    // MARK: - Actions - Reading

    /// Follows `scrollView` from here on, as if its bar showed, or nothing
    /// where it is nil. `setHidden` is kept for as long as it does.
    func read(_ scrollView: UIScrollView?, setHidden: @escaping (Bool) -> Void) {
        stop()
        guard let scrollView else { return }
        self.scrollView = scrollView
        self.setHidden = setHidden
        scrollView.panGestureRecognizer.addTarget(self, action: #selector(fingerMoved))
        offsetObservation = scrollView.observe(\.contentOffset) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.pageMoved() }
        }
    }

    /// Lets go of the page, and forgets how it scrolled.
    func stop() {
        rest?.cancel()
        rest = nil
        offsetObservation = nil
        scrollView?.panGestureRecognizer.removeTarget(self, action: #selector(fingerMoved))
        scrollView = nil
        setHidden = nil
        run = MobileBarScrollRun()
    }

    @objc private func fingerMoved(_ recognizer: UIPanGestureRecognizer) {
        if recognizer.state == .began { run.begin() }
    }

    private func pageMoved() {
        guard let place else { return }
        if isMovedByFinger, !isPinched {
            say(run.scrolled(to: place))
        } else {
            run.moved(to: place)
        }
        rest?.cancel()
        if run.hidesBar, place.alwaysShowsBar { awaitRest() }
    }

    /// Where the page is now, its insets counted in.
    private var place: MobileBarScrollRun.Place? {
        guard let scrollView else { return nil }
        let insets = scrollView.adjustedContentInset
        return MobileBarScrollRun.Place(
            offset: scrollView.contentOffset.y + insets.top,
            length: scrollView.contentSize.height + insets.top + insets.bottom - scrollView.bounds.height)
    }

    // MARK: - Actions - Rest

    /// Brings the bar back once the page has come to rest where it always
    /// shows.
    private func awaitRest() {
        rest = Task { [weak self] in
            repeat {
                try? await Task.sleep(for: Self.restDelay)
                guard !Task.isCancelled else { return }
            } while self?.isMovedByFinger == true
            self?.pageRested()
        }
    }

    private func pageRested() {
        guard let place else { return }
        say(run.rested(at: place))
    }

    // MARK: - Actions - Answering

    private func say(_ hides: Bool?) {
        guard let hides, !(hides && keyboardFocusIsBesidePage) else { return }
        setHidden?(hides)
    }
}

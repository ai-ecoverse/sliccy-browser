import UIKit

/// Scrolls the list under a lift while the finger holds it near the list's top
/// or bottom edge, faster the nearer it is, until the list ends, and a line of
/// cards in that list the same way near its left and right edges. The sidebar
/// takes a drop over all of itself, above its lists, so the system never
/// scrolls them for a drag.
///
/// The display link moves the list between layout passes, and the list tells
/// the lift how far it went as it does for any other scroll.
@MainActor
final class BrowserMobileDragEdgeScroller: NSObject {
    // MARK: - Types

    /// One way a scroll view scrolls, by the measures that lie along it.
    @MainActor
    private struct Axis {
        // MARK: - Static Variables

        static let down = Axis(
            position: \.y, length: \.height, start: \.minY, end: \.maxY, startInset: \.top, endInset: \.bottom,
            covered: \.adjustedContentInset, maximumStep: 14)
        /// What insets a line of cards lets its first and last card rest in the
        /// middle, and covers none of it. It moves slower, as its cards are large
        /// and few pass at a time.
        static let across = Axis(
            position: \.x, length: \.width, start: \.minX, end: \.maxX, startInset: \.left, endInset: \.right,
            covered: \.safeAreaInsets, maximumStep: 6)

        // MARK: - Variables

        let position: WritableKeyPath<CGPoint, CGFloat>
        let length: KeyPath<CGSize, CGFloat>
        let start: KeyPath<CGRect, CGFloat>
        let end: KeyPath<CGRect, CGFloat>
        let startInset: KeyPath<UIEdgeInsets, CGFloat>
        let endInset: KeyPath<UIEdgeInsets, CGFloat>
        /// How much of the scroll view something else lies over.
        let covered: KeyPath<UIScrollView, UIEdgeInsets>
        /// The most the list moves in a sixtieth of a second, at its edge.
        let maximumStep: CGFloat

        // MARK: - Actions - Scrolling

        /// How far `scrollView` scrolls in a sixtieth of a second for a finger
        /// at `point` in `window`: toward its start near the one edge, toward
        /// its end near the other, and not at all between the two.
        func step(of scrollView: UIScrollView, at point: CGPoint, in window: UIWindow) -> CGFloat {
            let shown = scrollView.convert(scrollView.bounds.inset(by: scrollView[keyPath: covered]), to: window)
            let toStart = point[keyPath: position] - shown[keyPath: start]
            let toEnd = shown[keyPath: end] - point[keyPath: position]
            let nearest = min(toStart, toEnd)
            guard nearest < edgeBand else { return 0 }
            let strength = min(1 - nearest / edgeBand, 1)
            return toStart < toEnd ? -maximumStep * strength : maximumStep * strength
        }

        /// Scrolls `scrollView` by `distance`, no further than it goes.
        func scroll(_ scrollView: UIScrollView, by distance: CGFloat) {
            let inset = scrollView.adjustedContentInset
            let first = -inset[keyPath: startInset]
            let last = max(
                first,
                scrollView.contentSize[keyPath: length] + inset[keyPath: endInset]
                    - scrollView.bounds.size[keyPath: length])
            let offset = scrollView.contentOffset[keyPath: position]
            let next = min(max(offset + distance, min(first, offset)), max(last, offset))
            guard next != offset else { return }
            scrollView.contentOffset[keyPath: position] = next
        }
    }

    // MARK: - Static Variables

    /// How far from an edge of what shows of the list it begins to scroll.
    private static let edgeBand: CGFloat = 56
    /// The longest one frame counts for, so a late one never jumps.
    private static let longestFrame: TimeInterval = 1 / 30
    /// How far a list may reach past its scroll view as each measures itself.
    private static let tolerance: CGFloat = 1

    // MARK: - Variables

    private weak var window: UIWindow?
    private weak var state: BrowserSidebarReorderState?
    /// The list under the finger.
    private weak var scrollView: UIScrollView?
    /// The line of cards in that list under the finger.
    private weak var line: UIScrollView?
    /// Where the finger is, in the window.
    private var point = CGPoint.zero
    private var link: CADisplayLink?
    private var lastFrame: TimeInterval?

    /// What scrolls for where the finger is, and how far in a sixtieth of a
    /// second.
    private var steps: [(scrollView: UIScrollView, axis: Axis, length: CGFloat)] {
        guard let window else { return [] }
        return [(scrollView, Axis.down), (line, Axis.across)].compactMap { scrollView, axis in
            guard let scrollView, scrollView.window === window else { return nil }
            let length = axis.step(of: scrollView, at: point, in: window)
            return length == 0 ? nil : (scrollView, axis, length)
        }
    }

    // MARK: - Actions - Following

    /// Follows the finger that holds the lift of `state` at `point` in
    /// `window`, and scrolls the list there while it is near its edge.
    func follow(_ point: CGPoint, in window: UIWindow, for state: BrowserSidebarReorderState) {
        self.window = window
        self.state = state
        self.point = point
        scrollView = list(
            at: point, in: window, among: state.geometry.reachableScrollRegions,
            reachesBelow: !state.geometry.isCovered)
        line = scrollView.flatMap { line(at: point, in: $0) }
        if steps.isEmpty { stop() } else { start() }
    }

    /// Stops scrolling, as when the finger leaves or lets go.
    func stop() {
        link?.invalidate()
        link = nil
        lastFrame = nil
    }

    // MARK: - Actions - Scrolling

    private func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(advance))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func advance(_ link: CADisplayLink) {
        let steps = steps
        guard state?.isDragging == true, !steps.isEmpty else {
            stop()
            return
        }
        let elapsed = min(link.targetTimestamp - (lastFrame ?? link.timestamp), Self.longestFrame)
        lastFrame = link.targetTimestamp
        guard elapsed > 0 else { return }
        for step in steps { step.axis.scroll(step.scrollView, by: step.length * CGFloat(elapsed * 60)) }
    }

    // MARK: - Actions - Finding the list

    /// The scroll view of the list at `point`: the front one that covers one of
    /// `regions` there from side to side, which leaves out a page and whatever
    /// else scrolls in the window. Where a list `reachesBelow`, a finger over
    /// the buttons under it is still at its bottom edge. One that stands over
    /// the others, as an open tab group does, is left there instead.
    private func list(
        at point: CGPoint, in window: UIWindow, among regions: some Sequence<CGRect>, reachesBelow: Bool
    ) -> UIScrollView? {
        let above = regions.filter { $0.minX <= point.x && point.x < $0.maxX && $0.minY <= point.y }
        let lowest = reachesBelow ? above.max { $0.maxY < $1.maxY } : nil
        guard let region = above.first(where: { $0.contains(point) }) ?? lowest else { return nil }
        let inside = CGPoint(x: point.x, y: min(point.y, region.maxY - Self.tolerance))
        if let scrollView, scrollsDown(scrollView, over: region, at: inside, in: window) { return scrollView }
        return list(in: window) { self.scrollsDown($0, over: region, at: inside, in: window) }
    }

    /// The line of cards in `list` that shows at `point`, or nil where none
    /// does.
    private func line(at point: CGPoint, in list: UIScrollView) -> UIScrollView? {
        MobileLineScrollAnchorView.lines.allObjects.first { line in
            line.window === list.window && line.isDescendant(of: list)
                && line.convert(line.bounds, to: nil).contains(point)
        }
    }

    /// The front scroll view inside `view` that `matches`, the innermost of
    /// those one in another.
    private func list(in view: UIView, matches: (UIScrollView) -> Bool) -> UIScrollView? {
        guard !view.isHidden, view.alpha > 0 else { return nil }
        for subview in view.subviews.reversed() {
            if let found = list(in: subview, matches: matches) { return found }
        }
        guard let scrollView = view as? UIScrollView, matches(scrollView) else { return nil }
        return scrollView
    }

    /// Whether `scrollView` shows at `point`, covers `region` from side to side
    /// and moves nothing sideways, as a pager and a line of cards do.
    private func scrollsDown(
        _ scrollView: UIScrollView, over region: CGRect, at point: CGPoint, in window: UIWindow
    ) -> Bool {
        guard scrollView.window === window, !MobileLineScrollAnchorView.lines.contains(scrollView),
            scrollView.contentSize.width <= scrollView.bounds.width + Self.tolerance
        else { return false }
        let frame = scrollView.convert(scrollView.bounds, to: window)
        return frame.contains(point) && frame.minX <= region.minX + Self.tolerance
            && frame.maxX >= region.maxX - Self.tolerance
    }
}

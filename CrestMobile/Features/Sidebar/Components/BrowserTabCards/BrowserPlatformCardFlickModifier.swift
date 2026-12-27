import SwiftUI
import UIKit

/// Tells of a finger that moves the card out of its list, up or left, from
/// where it plainly goes that way.
///
/// A clear anchor in the card's place hangs the recognizer on the scroll view
/// around the card, above the card's own buttons, which would keep the drag
/// from one inside them. It answers only touches that begin on the card. The
/// scroll views around, the list and the Space pager, wait for it to give a touch
/// up, which it does as soon as the finger goes any other way.
struct BrowserPlatformCardFlickModifier: ViewModifier {
    let isEnabled: Bool
    let direction: BrowserTabCardFlick.Direction
    /// Whether the card may be moved now, by a finger that rested on it first
    /// or by one that did not.
    let mayBegin: (_ hasRested: Bool) -> Bool
    let changed: (BrowserTabCardFlick.Phase) -> Void

    func body(content: Content) -> some View {
        content.background {
            if isEnabled {
                MobileCardFlickAnchor(direction: direction, mayBegin: mayBegin, changed: changed)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct MobileCardFlickAnchor: UIViewRepresentable {
    let direction: BrowserTabCardFlick.Direction
    let mayBegin: (_ hasRested: Bool) -> Bool
    let changed: (BrowserTabCardFlick.Phase) -> Void

    func makeUIView(context: Context) -> MobileCardFlickAnchorView {
        let view = MobileCardFlickAnchorView()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: MobileCardFlickAnchorView, context: Context) {
        view.direction = direction
        view.mayBegin = mayBegin
        view.changed = changed
    }
}

/// Draws nothing and takes no touches; its frame is the card's at rest.
final class MobileCardFlickAnchorView: UIView {
    // MARK: - Static Variables

    /// How many times further up than sideways a finger goes in a flick up.
    private static let steepness: CGFloat = 2
    /// How long a finger stays before it rests on the card, as long as the
    /// system waits to open a menu.
    private static let restDelay: TimeInterval = 0.5

    /// How far under the list's foot a card may end and still show whole.
    private static let footTolerance: CGFloat = 1

    // MARK: - Variables

    var direction = BrowserTabCardFlick.Direction.up
    var mayBegin: (_ hasRested: Bool) -> Bool = { _ in false }
    var changed: (BrowserTabCardFlick.Phase) -> Void = { _ in }
    /// When the finger came down, on the system's uptime clock.
    private var touchBegan: TimeInterval = 0
    private lazy var recognizer: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(moved(_:)))
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = self
        return recognizer
    }()

    // MARK: - Initializers

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Hosting

    override func didMoveToWindow() {
        super.didMoveToWindow()
        recognizer.view?.removeGestureRecognizer(recognizer)
        guard window != nil else { return }
        enclosingScrollViews.first?.addGestureRecognizer(recognizer)
    }

    // MARK: - Actions - Moving

    /// How much of `movement` goes the way the card leaves.
    private func travel(_ movement: CGPoint) -> CGFloat {
        switch direction {
        case .up: -movement.y
        case .left: -movement.x
        }
    }

    /// Whether a finger moving at `velocity` takes the card along. In a pile
    /// every drag that goes left more than up or down does, so none that starts
    /// on a card changes the Space.
    private func takesCard(_ velocity: CGPoint) -> Bool {
        let speed = travel(velocity)
        return switch direction {
        case .up: speed > 0 && speed > Self.steepness * abs(velocity.x)
        case .left: speed > 0 && speed > abs(velocity.y)
        }
    }

    /// Whether the list has none of the card left to scroll up to, where a drag
    /// up is the list's until all of the card shows. In an open group, whose
    /// cards stand in lines, it is the group's until its last line shows.
    private var isWholeInList: Bool {
        guard direction == .up, let nearest = enclosingScrollViews.first else { return true }
        let isLine = nearest.contentSize.width > nearest.bounds.width + Self.footTolerance
        guard isLine || enclosingScrollViews.count > 1 else {
            let foot = nearest.contentSize.height + nearest.adjustedContentInset.bottom
            return nearest.bounds.maxY >= foot - Self.footTolerance
        }
        guard let list = enclosingScrollViews.dropFirst().first else { return true }
        let foot = list.bounds.maxY - list.adjustedContentInset.bottom
        return convert(bounds, to: list).maxY <= foot + Self.footTolerance
    }

    @objc private func moved(_ recognizer: UIPanGestureRecognizer) {
        let distance = travel(recognizer.translation(in: window))
        switch recognizer.state {
        case .began:
            // The card sets out from under the finger, not from where the
            // touch began.
            recognizer.setTranslation(.zero, in: window)
            changed(.moved(0))
        case .changed:
            changed(.moved(distance))
        case .ended:
            changed(.ended(distance: distance, speed: travel(recognizer.velocity(in: window))))
        case .cancelled, .failed:
            changed(.cancelled)
        default:
            break
        }
    }
}

extension MobileCardFlickAnchorView: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard bounds.contains(touch.location(in: self)) else { return false }
        touchBegan = touch.timestamp
        return mayBegin(false)
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === recognizer else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        let hasRested = ProcessInfo.processInfo.systemUptime - touchBegan >= Self.restDelay
        return takesCard(recognizer.velocity(in: window)) && isWholeInList && mayBegin(hasRested)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        guard let scrollView = otherGestureRecognizer.view as? UIScrollView else { return false }
        return otherGestureRecognizer === scrollView.panGestureRecognizer && isDescendant(of: scrollView)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        !(otherGestureRecognizer is UIPanGestureRecognizer)
    }
}

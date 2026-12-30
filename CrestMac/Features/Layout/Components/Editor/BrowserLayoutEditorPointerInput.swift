import AppKit
import SwiftUI

/// The pointer over one of the layout editor's handles, taken in AppKit, as
/// the canvas takes it over a piece: the hover, a press that moves into a
/// drag, and a click. The handle draws itself in SwiftUI underneath.
struct BrowserLayoutEditorPointerInput: NSViewRepresentable {
    // MARK: - Types

    final class Input: NSView {
        // MARK: - Variables

        var input: BrowserLayoutEditorPointerInput?
        /// The way the window reads.
        var direction = LayoutDirection.leftToRight
        /// Where the press began, in the window, while the button is down.
        private var press: CGPoint?
        /// Whether the press has moved far enough to be a drag.
        private var isDragging = false
        private lazy var tracking = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)

        // MARK: - Initializers

        override init(frame: NSRect) {
            super.init(frame: frame)
            addTrackingArea(tracking)
            setAccessibilityElement(false)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        // MARK: - Actions - Input

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            if let cursor = input?.cursor { addCursorRect(bounds, cursor: cursor) }
        }

        override func mouseEntered(with event: NSEvent) {
            input?.hover(true)
        }

        override func mouseExited(with event: NSEvent) {
            input?.hover(false)
        }

        override func mouseDown(with event: NSEvent) {
            press = event.locationInWindow
            isDragging = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let press, let input else { return }
            let translation = translation(from: press, to: event.locationInWindow)
            if !isDragging, hypot(translation.width, translation.height) < input.dragDistance { return }
            isDragging = true
            input.drag(translation)
        }

        override func mouseUp(with event: NSEvent) {
            defer {
                press = nil
                isDragging = false
            }
            guard press != nil, let input else { return }
            if isDragging {
                input.dragEnd()
            } else {
                input.click()
            }
        }

        /// How far the pointer has moved from `start` to `end`, across and
        /// down from the leading edge, as the layout counts.
        private func translation(from start: CGPoint, to end: CGPoint) -> CGSize {
            let across = end.x - start.x
            return CGSize(width: direction == .leftToRight ? across : -across, height: start.y - end.y)
        }
    }

    // MARK: - Variables

    /// The cursor over the handle, or nil for the arrow.
    var cursor: NSCursor?
    /// How far a press moves before it is a drag.
    var dragDistance: CGFloat = 2
    var hover: (Bool) -> Void = { _ in }
    /// Takes how far a drag has moved.
    var drag: (CGSize) -> Void
    var dragEnd: () -> Void
    var click: () -> Void

    // MARK: - Actions - Hosting

    func makeNSView(context: Context) -> Input {
        Input()
    }

    func updateNSView(_ view: Input, context: Context) {
        let cursorChanged = view.input?.cursor !== cursor
        view.input = self
        view.direction = context.environment.layoutDirection
        if cursorChanged { view.window?.invalidateCursorRects(for: view) }
    }
}

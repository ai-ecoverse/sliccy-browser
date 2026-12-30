import AppKit
import SwiftUI

/// The pointer over a tile of the editor's tray, taken in AppKit, as the
/// canvas takes it over a piece: a press that moves picks a new piece of what
/// the tile shows up into the editor, where the session follows it to the
/// release, and a click let go over the tile does what the tile says.
struct BrowserLayoutEditorTileGrip: NSViewRepresentable {
    // MARK: - Types

    final class Grip: NSView {
        // MARK: - Variables

        var part: BrowserLayoutPart?
        /// Whether a press that moves picks a new piece up.
        var lifts = false
        /// What a click does, or nil where it does nothing.
        var click: (() -> Void)?
        var session: BrowserLayoutEditorSession?
        var hoverChanged: ((Bool) -> Void)?
        /// Where the press began, in the window, until it moves far enough
        /// to pick a piece up or is let go.
        private var press: CGPoint?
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

        override func mouseEntered(with event: NSEvent) {
            hoverChanged?(true)
        }

        override func mouseExited(with event: NSEvent) {
            hoverChanged?(false)
        }

        override func mouseDown(with event: NSEvent) {
            press = lifts || click != nil ? event.locationInWindow : nil
        }

        override func mouseDragged(with event: NSEvent) {
            guard lifts, let press, let part, let session, let window,
                hypot(event.locationInWindow.x - press.x, event.locationInWindow.y - press.y)
                    >= BrowserLayoutEditorSession.liftDistance,
                let start = session.point(press, in: window),
                let location = session.point(event.locationInWindow, in: window)
            else { return }
            self.press = nil
            hoverChanged?(false)
            // Once lifted, the session follows the pointer to the release.
            session.lift(part.unsized(id: UUID()), at: location, pressedAt: start)
            session.move(to: location)
        }

        override func mouseUp(with event: NSEvent) {
            defer { press = nil }
            guard press != nil, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
            click?()
        }
    }

    // MARK: - Variables

    let part: BrowserLayoutPart
    /// Whether a press that moves picks a new piece up.
    let lifts: Bool
    let session: BrowserLayoutEditorSession
    /// What a click does, or nil where it does nothing.
    let click: (() -> Void)?
    let hoverChanged: (Bool) -> Void

    // MARK: - Actions - Hosting

    func makeNSView(context: Context) -> Grip {
        Grip()
    }

    func updateNSView(_ grip: Grip, context: Context) {
        grip.part = part
        grip.lifts = lifts
        grip.click = click
        grip.session = session
        grip.hoverChanged = hoverChanged
        grip.toolTip = String(localized: part.title)
    }
}

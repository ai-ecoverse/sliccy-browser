import AppKit

/// Keeps its frame out of the strip AppKit hands the window server to drag the
/// window from, before any pointer reaches it.
///
/// Under a title bar, AppKit leaves out of the strip an enabled `NSControl` that
/// accepts first responder, but not a plain view, whatever that view answers for
/// `mouseDownCanMoveWindow`. This is a control with nothing to draw or press,
/// which stands under a control SwiftUI draws there
/// (`BrowserWindowTitleBarControlAreaView`).
@MainActor
final class BrowserWindowTitleBarDragExclusionView: NSControl {
    // MARK: - Variables

    /// AppKit asks this before it leaves a control out of the strip. Neither a
    /// press nor the Tab key reaches this one, so it never takes the keyboard.
    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { false }

    // MARK: - Actions - Hit Testing

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    // MARK: - Actions - Strip

    /// Has AppKit work the strip out again from where this view is now. AppKit
    /// does so by itself when a view is shown, hidden, added or removed, but not
    /// when SwiftUI moves the view holding this one.
    func refreshStrip() {
        guard !isHidden else { return }
        isHidden = true
        isHidden = false
    }
}

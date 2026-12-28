import AppKit
import SwiftUI

/// Lies behind one of Settings' columns, the list or the page, and scrolls
/// Settings sideways to that column as a control in it takes the keyboard, so
/// what a person types is in sight in a window too narrow for both columns.
struct BrowserSettingsFocusReveal: NSViewRepresentable {
    func makeNSView(context: Context) -> BrowserSettingsFocusRevealView { BrowserSettingsFocusRevealView() }

    func updateNSView(_ view: BrowserSettingsFocusRevealView, context: Context) {}
}

final class BrowserSettingsFocusRevealView: NSView {
    // MARK: - Variables

    private var firstResponderObservation: NSKeyValueObservation?

    /// The control in this column that has the keyboard, or nil while none
    /// does. A field hands the keyboard to the window's editor, which types
    /// for it.
    private var focusedControl: NSView? {
        guard let responder = window?.firstResponder as? NSView, let columns = enclosingScrollView?.documentView
        else { return nil }
        let control = (responder as? NSText)?.delegate as? NSView ?? responder
        guard control !== columns, control.isDescendant(of: columns) else { return nil }
        let middle = convert(control.bounds, from: control).midX
        return bounds.minX...bounds.maxX ~= middle ? control : nil
    }

    // MARK: - Actions - Window

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        firstResponderObservation = window?.observe(\.firstResponder) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.keyboardMoved() }
        }
    }

    // MARK: - Actions - Focus

    /// A click leaves the columns where they are, unless it is in a field: a
    /// page picked in the list keeps as much of itself in sight as it had.
    private func keyboardMoved() {
        guard let focusedControl else { return }
        guard focusedControl is NSTextField || focusedControl is NSText || NSApp.currentEvent?.type == .keyDown
        else { return }
        // Once the press that focused a field has ended, so the field's text
        // never moves under the pointer that is selecting in it.
        RunLoop.main.perform(inModes: [.default]) { [weak self] in
            MainActor.assumeIsolated { self?.reveal() }
        }
    }

    /// Scrolls sideways to the whole column, or to the control alone where the
    /// column is wider than what shows of Settings.
    private func reveal() {
        guard let focusedControl, let clip = enclosingScrollView?.contentView else { return }
        let shown = convert(clip.bounds, from: clip)
        let control = convert(focusedControl.bounds, from: focusedControl)
        let target = bounds.width <= shown.width ? bounds : control
        scrollToVisible(NSRect(x: target.minX, y: shown.minY, width: target.width, height: shown.height))
    }
}

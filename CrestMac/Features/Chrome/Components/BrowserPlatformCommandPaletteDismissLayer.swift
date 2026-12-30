import AppKit
import SwiftUI

/// The space around a palette grown out of an address field, which a click
/// closes the palette from. It is a view of its own, as the page below is, so
/// a click over the page reaches it first, which closes the palette and leaves
/// the click to the page.
struct BrowserPlatformCommandPaletteDismissLayer: NSViewRepresentable {
    let dismiss: () -> Void
    /// Closes the palette at once, for a press that goes on to the page, where
    /// `dismiss` takes its time.
    var leave: (() -> Void)?

    func makeNSView(context: Context) -> ClickView { ClickView() }

    func updateNSView(_ view: ClickView, context: Context) {
        view.dismiss = dismiss
        view.leave = leave ?? dismiss
    }

    final class ClickView: NSView {
        var dismiss: () -> Void = {}
        var leave: () -> Void = {}
        private let pressLanding = BrowserPalettePressLanding()

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            pressLanding.watch(self, isOpen: { true }, leave: { [weak self] in self?.leave() })
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { dismiss() }
        override func rightMouseDown(with event: NSEvent) { dismiss() }
        override func isAccessibilityElement() -> Bool { false }
    }
}

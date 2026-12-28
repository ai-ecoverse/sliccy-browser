import AppKit
import SwiftUI

/// Shows what a page asks for its site over the page while it is in full
/// screen in its engine's own window. Only the page's view is in that window,
/// so the card goes on the view itself, and leaves it with full screen.
struct BrowserFullscreenWindowPermission: NSViewRepresentable {
    // MARK: - Variables

    let page: BrowserPage

    // MARK: - Actions - Presentation

    func makeCoordinator() -> NSHostingView<BrowserFullscreenPermission> {
        NSHostingView(rootView: BrowserFullscreenPermission(page: page))
    }

    func makeNSView(context: Context) -> NSView {
        let card = context.coordinator
        let webView = page.nativeView
        card.translatesAutoresizingMaskIntoConstraints = false
        webView.addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: webView.topAnchor, constant: BrowserRootMetrics.noticeInset),
            card.trailingAnchor.constraint(equalTo: webView.trailingAnchor, constant: -BrowserRootMetrics.noticeInset),
        ])
        return NSView()
    }

    func updateNSView(_ view: NSView, context: Context) {}

    static func dismantleNSView(_ view: NSView, coordinator card: NSHostingView<BrowserFullscreenPermission>) {
        card.removeFromSuperview()
    }
}

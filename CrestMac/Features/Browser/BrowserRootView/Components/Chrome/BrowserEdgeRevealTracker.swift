import SwiftUI

/// Adds the Mac window server's pointer tracking to something that hides off
/// one of the window's edges, without taking any input away from the page
/// underneath it: the collapsed sidebar, or a side or bar that hides until
/// pointed at. It spans the room it is given, with the strip `strip` deep
/// along `edge`, and reports whether the pointer is reaching for that edge.
struct BrowserEdgeRevealTracker: NSViewRepresentable {
    // MARK: - Variables

    let strip: CGFloat
    let edge: Edge
    /// How long the pointer stays on the strip, inside the window, before it
    /// counts as reaching for the edge.
    var revealDelay: @MainActor () -> Duration = { .zero }
    let onHoverChange: @MainActor @Sendable (Bool) -> Void

    // MARK: - Actions - Representation

    func makeNSView(context: Context) -> BrowserEdgeRevealTrackingView {
        BrowserEdgeRevealTrackingView(onHoverChange: onHoverChange)
    }

    func updateNSView(_ nsView: BrowserEdgeRevealTrackingView, context: Context) {
        nsView.onHoverChange = onHoverChange
        nsView.revealDelay = revealDelay
        nsView.setStrip(width: strip, along: stripRectEdge(in: context.environment.layoutDirection))
    }

    /// AppKit keeps its coordinates left to right and bottom to top whatever
    /// the layout direction, so the edge is resolved to a side here.
    private func stripRectEdge(in layoutDirection: LayoutDirection) -> CGRectEdge {
        if edge == .top { return .maxYEdge }
        if edge == .bottom { return .minYEdge }
        return (edge == .leading) == (layoutDirection == .leftToRight) ? .minXEdge : .maxXEdge
    }
}

import SwiftUI

/// Brings a hiding side or bar out as the pointer reaches its edge of the
/// window. AppKit watches for that across the whole room this is given, where
/// the page itself and the window's resize border would keep a hover of
/// SwiftUI's from it.
struct BrowserLayoutEdgeReach: View {
    // MARK: - Variables

    let reveal: BrowserLayoutEdgeReveal
    let edge: LayoutEdge

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserEdgeRevealTracker(strip: BrowserLayoutPlan.revealStrip, edge: edge.edge) { [reveal] isReached in
            if isReached { reveal.reach() }
        }
    }
}

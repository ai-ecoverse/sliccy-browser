import AppKit
import SwiftUI

/// A hosting view on the stage that takes hits only over the part of it its
/// content stands in: the sidebar's, which fills the stage so the sidebar's
/// frames read as the window's, and the page bar's, which fills the page.
final class BrowserShellStageRegionHostingView<Content: View>: NSHostingView<Content> {
    // MARK: - Variables

    /// Where the content stands, in this view's coordinates.
    var hitRegion = NSRect.zero
    /// A second place the content stands, as a bar along the page's bottom
    /// does beside the one along its top.
    var lowerHitRegion = NSRect.zero
    /// The window's corner, where it holds pieces at a bar's start apart
    /// from the bar.
    var cornerHitRegion = NSRect.zero
    /// Whether the content takes every hit over the view for now, as a bar
    /// does while a flyout of its own stands over the page.
    var takesEveryHit: @MainActor () -> Bool = { false }

    // MARK: - Actions - Hits

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard
            hitRegion.contains(local) || lowerHitRegion.contains(local) || cornerHitRegion.contains(local)
                || takesEveryHit()
        else { return nil }
        return super.hitTest(point)
    }
}

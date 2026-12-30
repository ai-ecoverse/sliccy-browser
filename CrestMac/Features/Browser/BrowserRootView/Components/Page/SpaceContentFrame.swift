import SwiftUI

/// The frame a Space's page has at rest: where it stands in the page area,
/// its corners and the seam between its edge and the page. It is the frame
/// `BrowserRootContentSurface` draws around each page.
struct SpaceContentFrame: Equatable {
    // MARK: - Variables

    /// The corner of the frame's edge.
    let cornerRadius: CGFloat
    /// The gap between the frame's edge and the page inside it.
    let seamWidth: CGFloat
    /// How far the frame's edge stands inside the page area.
    let insets: EdgeInsets
    /// Whether the frame draws an edge and a shadow.
    let showsBoundary: Bool

    /// The corner of the page inside the seam.
    var pageCornerRadius: CGFloat { max(0, cornerRadius - seamWidth) }

    // MARK: - Initializers

    /// No frame, with the page out to the page area's own edges.
    init() {
        cornerRadius = 0
        seamWidth = 0
        insets = EdgeInsets()
        showsBoundary = false
    }

    /// The frame `appearance` gives a page beside a `docked` sidebar at
    /// `edge`, or beside none.
    init(_ appearance: BrowserChromeAppearance, docked: Bool, at edge: HorizontalEdge?, direction: LayoutDirection) {
        cornerRadius = appearance.pageCornerRadius
        seamWidth = appearance.seamWidth
        insets = appearance.pageInsets(docked: docked, at: edge, direction: direction)
        showsBoundary = !appearance.borderless
    }

    // MARK: - Actions - Layout

    /// Where the page inside the frame shows in `bounds`, measured down from
    /// the top, on the pixels of a display of `scale` where SwiftUI lays the
    /// page out at rest. A seam ends between two pixels at some scales.
    func pageRect(in bounds: CGRect, direction: LayoutDirection, scale: CGFloat) -> CGRect {
        let left = (direction == .leftToRight ? insets.leading : insets.trailing) + seamWidth
        let right = (direction == .leftToRight ? insets.trailing : insets.leading) + seamWidth
        let top = insets.top + seamWidth
        let bottom = insets.bottom + seamWidth
        let onPixel = { (edge: CGFloat) in (edge * scale + 0.5).rounded(.down) / scale }
        let origin = CGPoint(x: onPixel(bounds.minX + left), y: onPixel(bounds.minY + top))
        return CGRect(
            x: origin.x, y: origin.y,
            width: max(0, onPixel(bounds.maxX - right) - origin.x),
            height: max(0, onPixel(bounds.maxY - bottom) - origin.y))
    }
}

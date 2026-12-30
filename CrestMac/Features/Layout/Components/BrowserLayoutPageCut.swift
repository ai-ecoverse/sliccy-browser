import SwiftUI

/// All the room it is given but the pages side by side below `edge`, each with
/// its rounded corners, drawn with the even-odd rule. SwiftUI mirrors it where
/// the app reads right to left.
struct BrowserLayoutPageCut: Shape {
    // MARK: - Variables

    let edge: CGFloat
    /// Where the first page starts, and how wide each one is.
    let leading: CGFloat
    let widths: [CGFloat]
    let radius: CGFloat

    // MARK: - Actions - Drawing

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        var x = rect.minX + leading
        for width in widths {
            // Down past the room, where the page's lower corners don't show.
            let page = CGRect(x: x, y: rect.minY + edge, width: width, height: rect.height + 2 * radius)
            path.addPath(
                Path(roundedRect: page, cornerRadius: radius, style: .continuous)
                    .intersection(Path(rect)))
            x += width + BrowserSplitLayoutMetrics.interCardGap
        }
        return path
    }
}

import CoreGraphics

/// How much of a page a window's pictures of its tabs keep, and how soon a tab
/// is pictured.
struct BrowserTabPictureShape {
    // MARK: - Static Variables

    /// The top of a page, as much as a tab's preview draws.
    static let preview = BrowserTabPictureShape(tallestAspectRatio: 0.75, settleDelay: .milliseconds(1500))
    /// Enough of a page for the tallest card a tab list draws, which stands
    /// a little over one and a half times its width. A card without a picture
    /// stands empty in the list, so a tab only looked at in passing gets one.
    static let card = BrowserTabPictureShape(tallestAspectRatio: 1.6, settleDelay: .milliseconds(600))

    // MARK: - Variables

    /// The tallest a picture is kept, as height over width. A taller page
    /// keeps its top.
    let tallestAspectRatio: CGFloat
    /// How long a tab shows before it is pictured, so a switch never waits on a
    /// picture and a tab passed through on the way to another is skipped.
    let settleDelay: Duration
}

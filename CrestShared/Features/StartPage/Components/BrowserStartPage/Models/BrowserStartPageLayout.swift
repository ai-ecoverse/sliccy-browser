import SwiftUI

/// How much room a shell gives the start page, and what it draws behind it.
///
/// The desktop and the expanded touch layout both draw the same wide page; the
/// phone draws a narrower one that scrolls over the Space's banner. Everything
/// that differs between them is measured here, so the surface itself stays one
/// view rather than one view per shell.
struct BrowserStartPageLayout: Equatable {
    // MARK: - Static Variables

    /// The width under which a page is narrow.
    private static let narrowWidth: CGFloat = 420

    static let macOSPage = BrowserStartPageLayout(
        spacing: 28,
        padding: 40,
        narrowPadding: 40,
        verticalPadding: 40,
        maximumWidth: 820,
        markSize: 60,
        privateNoticeSpacing: 6,
        scrollsContent: false,
        alignment: .center,
        alwaysBounces: false,
        showsSpaceBanner: false,
        backgroundIgnoresSafeArea: false
    )

    static let mobileRegularPage = BrowserStartPageLayout(
        spacing: 28,
        padding: 40,
        narrowPadding: 16,
        verticalPadding: 16,
        maximumWidth: 820,
        markSize: 48,
        privateNoticeSpacing: 6,
        scrollsContent: true,
        alignment: .center,
        alwaysBounces: false,
        showsSpaceBanner: false,
        backgroundIgnoresSafeArea: true
    )

    static let mobileCompactPage = BrowserStartPageLayout(
        spacing: 22,
        padding: 24,
        narrowPadding: 24,
        verticalPadding: 24,
        maximumWidth: 620,
        markSize: 48,
        privateNoticeSpacing: 6,
        scrollsContent: true,
        alignment: .top,
        alwaysBounces: true,
        showsSpaceBanner: true,
        backgroundIgnoresSafeArea: true
    )

    // MARK: - Variables

    let spacing: CGFloat
    /// The room beside the stack, and the room beside it on a narrow page.
    let padding: CGFloat
    let narrowPadding: CGFloat
    /// The least room over and under it.
    let verticalPadding: CGFloat
    let maximumWidth: CGFloat
    /// The side of the app icon over the title. A Mac icon keeps the system's
    /// margin around its rounded square, so the Mac gives it more room to
    /// draw the square as large as touch does.
    let markSize: CGFloat
    let privateNoticeSpacing: CGFloat
    /// Whether the stack scrolls, for a shell whose keyboard can cover it or
    /// whose window can be shorter than it.
    let scrollsContent: Bool
    /// Where a stack that scrolls stands on a page taller than it.
    let alignment: Alignment
    /// Whether a stack that scrolls also answers a drag while all of it shows.
    let alwaysBounces: Bool
    /// Whether the Space's banner shows behind the stack instead of nothing.
    let showsSpaceBanner: Bool
    /// Whether the backdrop reaches under the system safe areas.
    ///
    /// Touch extends it so the banner meets the screen's edges; the desktop
    /// leaves its clear backdrop inside the window's safe area, which is what
    /// keeps the stack centred on the page area rather than on the window.
    let backgroundIgnoresSafeArea: Bool

    // MARK: - Actions - Measuring

    /// The room beside the stack on a page `width` wide.
    func padding(in width: CGFloat?) -> CGFloat {
        (width ?? .infinity) < Self.narrowWidth ? narrowPadding : padding
    }
}

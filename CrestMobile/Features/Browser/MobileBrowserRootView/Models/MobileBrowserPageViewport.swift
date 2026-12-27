import SwiftUI
import UIKit

/// Everything a mobile surface has to know to render one live web page at the
/// right size: whether it draws through the system safe areas, what those areas
/// measure, how much floating chrome covers its top or bottom, and whether it runs on
/// under a side toolbar.
///
/// They travel together because they are only ever right together. A tab
/// presented on its own and the same tab presented as a split card resolve one
/// value in `MobileBrowserDetailView` and hand it to one page view, so a card
/// cannot drift into a different viewport treatment than the plain tab it is.
///
/// `systemSafeAreaInsets` is carried as data rather than read from the hosting
/// view for the same reason. Every page the content area draws — the shown
/// tab, an iPad split column, a tab the iPhone address bar's swipe slides in —
/// is handed the one measurement `MobileBrowserDetailView` takes, so none of
/// them can lay its web content out on a different row from the others.
struct MobileBrowserPageViewport: Equatable {
    // MARK: - Static Variables

    /// The 44-point controls plus six points above and below their glass scope.
    static let compactToolbarHeight: CGFloat = 56
    /// The room the bar keeps once it has shrunk to the site's name.
    static let compactDomainChipHeight: CGFloat = 44

    /// A page that stays inside the bounds its container gives it: the iPad's
    /// rounded detail surface and every iPad split column, where the window
    /// chrome — not the page — owns the safe areas.
    static let inline = MobileBrowserPageViewport(
        obscuresSystemSafeAreas: false,
        systemSafeAreaInsets: .zero,
        bottomChromeHeight: 0
    )

    // MARK: - Variables

    /// Whether the page draws through the system safe areas and absorbs them
    /// itself, which is how every compact full-bleed surface presents a page.
    let obscuresSystemSafeAreas: Bool
    /// The window's safe areas as SwiftUI reports them for the page area,
    /// including any chrome inset above the page.
    let systemSafeAreaInsets: UIEdgeInsets
    /// The edge of the page a bar stands at, which keeps room there as it
    /// shrinks and grows, or nil where none does.
    var barEdge: BarEdge? = .bottom
    /// The floating chrome that covers the top of the page, reported to WebKit
    /// as obscured like the chrome at its bottom. A page whose own fixed header
    /// must stand clear of it takes this into `webViewFrameInsets.top` instead.
    var topChromeHeight: CGFloat = 0
    /// How far below the page's own top a bar there starts, or above it where
    /// less than nothing.
    var topBarOffset: CGFloat = 0
    /// The floating chrome that covers the bottom of the page, reported to
    /// WebKit as obscured rather than subtracted from the web view's frame.
    let bottomChromeHeight: CGFloat
    /// Whether the page runs on under the side toolbar, which then covers part
    /// of it, rather than standing beside it.
    var runsUnderSideToolbar = false

    /// How far the web view's frame stands in from its host: clear of the
    /// side and top safe areas, and full height so content scrolls on under
    /// the bottom chrome. A page that runs under the side toolbar takes the
    /// room at its sides too.
    var webViewFrameInsets: UIEdgeInsets {
        guard obscuresSystemSafeAreas else { return .zero }
        return UIEdgeInsets(
            top: systemSafeAreaInsets.top,
            left: runsUnderSideToolbar ? 0 : systemSafeAreaInsets.left,
            bottom: 0,
            right: runsUnderSideToolbar ? 0 : systemSafeAreaInsets.right
        )
    }

    /// What the bottom safe area and the chrome cover of the page.
    var chromeOverlayInsets: UIEdgeInsets {
        guard obscuresSystemSafeAreas else { return .zero }
        return Self.chromeOverlayInsets(
            safeAreaInsets: systemSafeAreaInsets,
            topChromeHeight: topChromeHeight,
            bottomChromeHeight: bottomChromeHeight
        )
    }

    /// The range WebKit's viewport moves through as the compact toolbar
    /// shrinks to the site's name and grows back, at whichever edge it stands.
    var viewportRangeInsets: (minimum: UIEdgeInsets, maximum: UIEdgeInsets) {
        guard obscuresSystemSafeAreas else {
            return (minimum: UIEdgeInsets.zero, maximum: UIEdgeInsets.zero)
        }
        return (
            minimum: rangeInsets(barHeight: Self.compactDomainChipHeight),
            maximum: rangeInsets(barHeight: Self.compactToolbarHeight)
        )
    }

    // MARK: - Actions - Insets

    /// SwiftUI's directional safe area as the physical one UIKit lays out with.
    static func systemSafeAreaInsets(
        _ insets: EdgeInsets,
        layoutDirection: LayoutDirection
    ) -> UIEdgeInsets {
        let isRightToLeft = layoutDirection == .rightToLeft
        return UIEdgeInsets(
            top: insets.top,
            left: isRightToLeft ? insets.trailing : insets.leading,
            bottom: insets.bottom,
            right: isRightToLeft ? insets.leading : insets.trailing
        )
    }

    /// What a bar `barHeight` tall would cover at the edge a bar stands at.
    private func rangeInsets(barHeight: CGFloat) -> UIEdgeInsets {
        Self.chromeOverlayInsets(
            safeAreaInsets: systemSafeAreaInsets,
            topChromeHeight: barEdge == .top ? topBarOffset + barHeight : 0,
            bottomChromeHeight: barEdge == .bottom ? barHeight : 0
        )
    }

    private static func chromeOverlayInsets(
        safeAreaInsets: UIEdgeInsets,
        topChromeHeight: CGFloat,
        bottomChromeHeight: CGFloat
    ) -> UIEdgeInsets {
        UIEdgeInsets(
            top: max(0, topChromeHeight),
            left: 0,
            bottom: safeAreaInsets.bottom + max(0, bottomChromeHeight),
            right: 0
        )
    }
}

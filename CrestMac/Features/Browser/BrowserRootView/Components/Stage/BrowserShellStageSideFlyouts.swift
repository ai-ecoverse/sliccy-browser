import Foundation

/// Which side of a customized layout has a list out over the page, as the
/// Space Selector's grows beside a rail. The stage raises that side above the
/// bars, so the list draws over them, and lets it take every press over the
/// page until the list goes.
@MainActor
final class BrowserShellStageSideFlyouts {
    // MARK: - Variables

    /// Whether the sidebar's list stands out over the page.
    var showsSidebar = false {
        didSet { if showsSidebar != oldValue { changed?() } }
    }
    /// Whether the list of the side across from the sidebar stands out over
    /// the page.
    var showsSecondary = false {
        didSet { if showsSecondary != oldValue { changed?() } }
    }
    /// Tells the stage a side's list came out or went.
    var changed: (() -> Void)?

    /// Whether either side's list stands out over the page.
    var isShown: Bool { showsSidebar || showsSecondary }
}

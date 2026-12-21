import SwiftUI

/// What glides a page's content to where it now lies as the top of the page
/// moves, where the page stands in a native view that Core Animation moves,
/// as on the Mac's Space pager, so SwiftUI lays nothing out while the page
/// moves.
@MainActor
protocol BrowserPageTopGlide: AnyObject, Sendable {
    /// Shows the page's content `offset` below where it now lies, past any
    /// glide still under way, and glides it back along `spring`.
    func glide(from offset: CGFloat, along spring: Spring)
}

extension EnvironmentValues {
    /// What glides the page as the top of the page moves, or nil where
    /// SwiftUI moves it.
    @Entry var browserPageTopGlide: (any BrowserPageTopGlide)? = nil
}

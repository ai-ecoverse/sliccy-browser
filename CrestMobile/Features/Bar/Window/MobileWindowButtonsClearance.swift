import SwiftUI

/// Keeps what a page shows clear of the window's own buttons, while the page's
/// color runs up under them.
private struct MobileWindowButtonsClearance: ViewModifier {
    // MARK: - Variables

    @Environment(\.browserSplitCardIsAtTop) private var isAtTop
    @Environment(\.mobilePageButtonsRoom) private var buttonsRoom

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content.safeAreaPadding(.top, isAtTop ? buttonsRoom : 0)
    }
}

extension View {
    /// Stands the view under the window's own buttons where they lie over the
    /// page area, unless another card of its split stands between.
    func clearsWindowButtons() -> some View {
        modifier(MobileWindowButtonsClearance())
    }
}

extension EnvironmentValues {
    /// How far the window's own buttons reach into the page area, or zero where
    /// they lie over something else.
    @Entry var mobilePageButtonsRoom: CGFloat = 0
}

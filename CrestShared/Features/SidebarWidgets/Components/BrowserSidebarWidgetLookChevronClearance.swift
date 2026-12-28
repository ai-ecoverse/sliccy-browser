import SwiftUI

/// Fades the end of a full card's title under the chevron while it shows,
/// as a tab's title fades under its close button, so the chevron never lies
/// over text.
struct BrowserSidebarWidgetLookChevronClearance: ViewModifier {
    // MARK: - Variables

    /// Whether the card's Hide stands past the chevron.
    let hasHide: Bool

    @Environment(\.browserSidebarWidgetShowCompact) private var showCompact
    @Environment(\.browserSidebarWidgetShowsCardControls) private var showsControls
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the chevron reaches in from the card's trailing edge.
    private var width: CGFloat {
        BrowserSidebarWidgetDeckStyle.quietControlDiameter
            + (hasHide ? BrowserSidebarWidgetDeckStyle.quietControlHitTarget : 0)
    }

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .modifier(
                BrowserSidebarTrailingControlClearance(width: width, isActive: showsControls && showCompact != nil)
            )
            .animation(CrestMotion.press.unlessReducingMotion(reduceMotion), value: showsControls)
    }
}

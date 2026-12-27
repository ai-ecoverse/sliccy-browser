import SwiftUI

/// A small paper capsule that reads something out in the layout editor over
/// whatever it lies on: a piece's size, a side's columns, a share.
struct BrowserLayoutEditorReadout: ViewModifier {
    // MARK: - Static Variables

    static let height: CGFloat = 22

    // MARK: - Variables

    var ink = CrestBrandPalette.ink
    /// The room at the capsule's ends, which one with controls to its edge
    /// keeps itself.
    var inset: CGFloat = 8

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(ink)
            .padding(.horizontal, inset)
            .frame(height: Self.height)
            .background { Capsule().fill(CrestBrandPalette.paper) }
            .crestElevation(.control)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

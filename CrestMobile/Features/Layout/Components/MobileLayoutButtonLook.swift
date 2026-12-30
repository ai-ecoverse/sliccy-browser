import SwiftUI

/// How a button of the layout draws where it stands: a glyph the size of a
/// finger, on its run's glass or on the side's own ground, or as the system
/// draws it from its label.
struct MobileLayoutButtonLook: ViewModifier {
    // MARK: - Static Variables

    static let size = CGSize(width: CrestLayout.minimumHitTarget, height: CrestLayout.minimumHitTarget)

    // MARK: - Variables

    let form: MobileLayoutPieceForm

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        if form.isSystemDrawn {
            content
        } else {
            content
                .labelStyle(.iconOnly)
                .font(CrestTypography.touchControlGlyph)
                .buttonStyle(CrestChromeButtonStyle(controlSize: Self.size, cornerRadius: Self.size.height / 2))
                .foregroundStyle(.primary)
                .frame(width: Self.size.width, height: Self.size.height)
        }
    }
}

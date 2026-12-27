import SwiftUI

/// Marks the place a carried button would take in a group or in the address
/// field, while the button itself is in a person's hand.
struct MobileLayoutLanding: ViewModifier {
    // MARK: - Static Variables

    static let opacity = 0.22

    // MARK: - Variables

    let isLanding: Bool

    @Environment(\.spaceChromeAccent) private var accent

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .opacity(isLanding ? 0 : 1)
            .background {
                if isLanding {
                    RoundedRectangle(cornerRadius: MobileLayoutPieceEditing.cornerRadius, style: .continuous)
                        .fill((accent ?? CrestBrandTheme.accent).opacity(Self.opacity))
                        .transition(.opacity)
                }
            }
    }
}

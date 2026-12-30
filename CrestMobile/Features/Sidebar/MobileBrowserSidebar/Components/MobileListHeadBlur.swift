import SwiftUI

/// Blurs the rows of a tab list lightly where they pass behind the Space's
/// name. The blur has no edge of its own, and shows only while rows are there.
struct MobileListHeadBlur: ViewModifier {
    // MARK: - Static Variables

    /// How far up from the list's upper edge its rows still show.
    static let reach: CGFloat = 44
    /// How far below the list's upper edge its rows start to fade. The first row
    /// rests clear of it.
    static let foot: CGFloat = 10
    /// How strongly the blur draws, so its own tint stays faint.
    private static let strength = 0.6

    // MARK: - Variables

    let isOverRows: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0), .init(color: .black, location: 0.4),
                            .init(color: .black, location: 0.7), .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                }
                .opacity(isOverRows ? Self.strength : 0)
                .animation(CrestMotion.contentReveal.unlessReducingMotion(reduceMotion), value: isOverRows)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

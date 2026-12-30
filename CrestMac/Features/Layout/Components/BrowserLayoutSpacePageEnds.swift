import SwiftUI

/// The ends of a piece whose Spaces page with a swipe, which keep each
/// Space's page in the piece: cut clean at rest, and while a swipe slides
/// the pages through them, faded over a short reach, so a page leaves and
/// comes into view softly.
/// The fade grows as a slide leaves a Space and shrinks as it reaches the
/// next, so a page at rest stands whole at the piece's ends.
struct BrowserLayoutSpacePageEnds: ViewModifier, Animatable {
    // MARK: - Static Variables

    /// How far each end fades halfway through a slide.
    private static let fadeWidth: CGFloat = 16

    // MARK: - Variables

    /// How many Spaces the swipes have carried the pages across, whole at
    /// rest.
    nonisolated var travel: CGFloat
    /// Whether the pages slide, rather than rest or fade in place.
    let softens: Bool

    nonisolated var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        // Full a sixth of the way into a slide, until a sixth before its end.
        let fade = softens ? Self.fadeWidth * min(1, 2 * abs(sin(.pi * travel))) : 0
        content.mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: fade)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: fade)
            }
            // The ends are alike, so the mask reads the same either way.
            .environment(\.layoutDirection, .leftToRight)
        }
    }
}

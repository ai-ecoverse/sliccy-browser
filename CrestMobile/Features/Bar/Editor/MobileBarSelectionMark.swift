import SwiftUI

/// The ring around the piece a tap selected in the bar's editor, and the badge
/// that takes it out.
struct MobileBarSelectionMark: View {
    // MARK: - Static Variables

    private static let ringWidth: CGFloat = 2
    private static let badgeSize: CGFloat = 22

    // MARK: - Variables

    let frame: CGRect
    /// Where the badge takes a touch, or nil for a piece that stays.
    let removeFrame: CGRect?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    // MARK: - Actions - Drawing

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .strokeBorder(CrestBrandTheme.accent, lineWidth: Self.ringWidth)
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
            if let removeFrame {
                Image(systemName: "minus")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(CrestBrandPalette.ink)
                    .frame(width: Self.badgeSize, height: Self.badgeSize)
                    .background(CrestBrandPalette.paper, in: .circle)
                    .crestElevation(.control)
                    .scaleEffect(hasAppeared || reduceMotion ? 1 : CrestMotion.entranceScale)
                    .position(x: removeFrame.midX, y: removeFrame.midY)
            }
        }
        .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: hasAppeared)
        .onAppear { hasAppeared = true }
    }
}

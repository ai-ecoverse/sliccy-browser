import SwiftUI

/// What the bar's editor draws over the whole screen, the bar and the system's
/// column included: the selected piece's ring and badge, and the piece a
/// finger carries.
struct MobileBarLift: View {
    // MARK: - Variables

    let bar: MobileBarModel
    /// The site the carried address shows, as the bar spells it.
    let siteName: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    // MARK: - Actions - Drawing

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                Color.clear
                selection(from: origin)
                carried(from: origin)
            }
            // The frames count from the left, whichever way the language
            // reads.
            .environment(\.layoutDirection, .leftToRight)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func selection(from origin: CGPoint) -> some View {
        if let frame = bar.editing.selectedFrame(in: bar.shown) {
            MobileBarSelectionMark(
                frame: frame.offsetBy(dx: -origin.x, dy: -origin.y),
                removeFrame: bar.editing.removeFrame(in: bar.shown, layoutDirection: layoutDirection)?
                    .offsetBy(dx: -origin.x, dy: -origin.y)
            )
            .id(bar.editing.selection)
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private func carried(from origin: CGPoint) -> some View {
        if let carry = bar.editing.carry, let frame = bar.editing.carriedFrame(in: bar.shown) {
            MobileBarCarriedPiece(carry: carry, size: frame.size, siteName: siteName)
                .environment(\.layoutDirection, layoutDirection)
                .position(x: frame.midX - origin.x, y: frame.midY - origin.y)
                // It keeps to the finger whatever else moves, and glides once
                // it is let go.
                .animation(
                    carry.isSettling ? CrestMotion.dragReorder.unlessReducingMotion(reduceMotion) : nil, value: frame
                )
                .id(carry.piece)
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
                .task(id: carry.isSettling) {
                    guard carry.isSettling else { return }
                    try? await Task.sleep(for: .seconds(DesignMotion.dragReorder.duration))
                    if !Task.isCancelled { bar.editing.settled() }
                }
        }
    }
}

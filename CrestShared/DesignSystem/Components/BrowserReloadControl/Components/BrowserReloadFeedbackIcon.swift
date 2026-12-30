import SwiftUI

struct BrowserReloadFeedbackIcon: View {
    // MARK: - Static Variables

    /// How far the arrowhead moves the ring below the symbol's middle, as a
    /// share of the symbol's size.
    private static let ringOffsetShare = 0.1

    // MARK: - Variables

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stopDegrees = 0.0

    let degrees: Double
    let showsStop: Bool
    let lateTurn: Bool
    let pointSize: CGFloat

    var body: some View {
        // The SF Symbol's arrowhead sits above the ring. Center the ring on
        // the pivot, then restore the symbol's original vertical alignment.
        let ringOffset = pointSize * Self.ringOffsetShare
        ZStack {
            BrowserChromeSymbolLabel(systemName: "arrow.clockwise", pointSize: pointSize)
                .offset(y: -ringOffset)
                .rotationEffect(.degrees(degrees))
                .offset(y: ringOffset)
                // Flatten each symbol before it fades: glass still lit from a
                // press draws any other solid until its opacity reaches zero.
                .compositingGroup()
                .opacity(showsStop ? 0 : 1)

            BrowserChromeSymbolLabel(systemName: "xmark", pointSize: pointSize)
                .rotationEffect(.degrees(stopDegrees))
                .onChange(of: showsStop) {
                    guard showsStop, !reduceMotion else { return }
                    // A quarter-turn leaves the X upright without unwinding on exit.
                    withAnimation(lateTurn ? CrestMotion.lateStopTurn : CrestMotion.stopSettle) {
                        stopDegrees += 90
                    }
                }
                .scaleEffect(showsStop ? 1 : CrestMotion.entranceScale)
                .animation(
                    (showsStop ? CrestMotion.stopSettle : CrestMotion.controlState).unlessReducingMotion(reduceMotion),
                    value: showsStop
                )
                .compositingGroup()
                .opacity(showsStop ? 1 : 0)
                .animation(
                    (showsStop ? CrestMotion.surface : CrestMotion.controlState).unlessReducingMotion(reduceMotion),
                    value: showsStop
                )
        }
    }
}

import SwiftUI

/// Shakes what it modifies side to side each time it meets a boundary, the
/// way a field refuses what it was given: the address bar when a swipe meets
/// an end of the Space, the sidebar when it is dragged against its least
/// width. Reduce Motion keeps it still and leaves a haptic to say it.
struct CrestBoundaryShake: ViewModifier {
    // MARK: - Static Variables

    /// Where each of the shake's swings ends, in points: the first goes
    /// furthest, each after it less far, and the last comes home.
    static let swings: [CGFloat] = [10, -8, 5, -3, 0]
    /// How long each of the shake's swings takes.
    static var swing: TimeInterval { CrestMotion.boundaryShakeTransition / Double(swings.count) }

    // MARK: - Variables

    /// How many times it met the boundary; each new hit shakes it once.
    let hits: Int
    /// Which way it swings: with the shake, or against one around it.
    private var direction: CGFloat = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Initializers

    init(hits: Int) {
        self.hits = hits
    }

    // MARK: - Actions - Presentation

    /// The shake that swings against the one that met the boundary `hits`
    /// times, on its clock, so what stands in both stays where it is.
    static func countering(hits: Int) -> CrestBoundaryShake {
        var shake = CrestBoundaryShake(hits: hits)
        shake.direction = -1
        return shake
    }

    func body(content: Content) -> some View {
        let swings = Self.swings.map { reduceMotion ? 0 : $0 * direction }
        let swing = Self.swing
        return
            content
            .environment(\.boundaryShakeHits, hits)
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: hits) { content, offset in
                content.offset(x: offset)
            } keyframes: { @Sendable _ in
                KeyframeTrack {
                    CubicKeyframe(swings[0], duration: swing)
                    CubicKeyframe(swings[1], duration: swing)
                    CubicKeyframe(swings[2], duration: swing)
                    CubicKeyframe(swings[3], duration: swing)
                    CubicKeyframe(swings[4], duration: swing)
                }
            }
    }
}

/// Keeps what it modifies still while a shake around it swings the rest.
struct CrestBoundaryShakeStill: ViewModifier {
    // MARK: - Variables

    @Environment(\.boundaryShakeHits) private var hits

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.modifier(CrestBoundaryShake.countering(hits: hits))
    }
}

extension EnvironmentValues {
    /// How many times the shake around the view here has met its boundary, or
    /// none where nothing around it shakes.
    @Entry var boundaryShakeHits = 0
}

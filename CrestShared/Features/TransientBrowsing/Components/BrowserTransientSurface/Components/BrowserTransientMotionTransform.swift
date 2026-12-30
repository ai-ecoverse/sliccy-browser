import SwiftUI

/// Animates the existing card without replacing its page or controls, on
/// SwiftUI's own clock, for a shell without a stage of its own.
///
/// A clock drives a released card's spring, and runs only while that spring
/// settles: a clock left running over a card at rest kept the main process
/// redrawing the open Peek for as long as it stayed open.
struct BrowserTransientMotionTransform: ViewModifier {
    // MARK: - Variables

    let motion: BrowserTransientStageMotion

    /// The release whose spring has run its course, which redraws the card
    /// once more so its clock stops.
    @State private var settledRelease: Date?

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        posed(content)
    }

    /// The card posed on each frame of SwiftUI's own clock while its spring
    /// settles.
    private func posed(_ content: Content) -> some View {
        let motionState = motion.state
        let size = motion.containerSize
        let shouldReduceMotion = motion.reduceMotion
        let pace = motion.pace
        let isSettling =
            motionState?.releasedAt != settledRelease
            && BrowserTransientMotion.isSettling(motionState, at: .now, reduceMotion: shouldReduceMotion, pace: pace)
        // Keep the native page attached while the outgoing card fades: the
        // clock pauses rather than leaving the card's tree.
        return TimelineView(
            .animation(minimumInterval: BrowserTransientMotion.frameInterval, paused: !isSettling)
        ) { timeline in
            // A paused clock keeps the moment it paused at; a card at rest
            // takes the pose its spring ends in.
            let date = isSettling ? timeline.date : .distantFuture
            content.visualEffect { card, geometry in
                let frame = geometry.frame(in: .named(BrowserTransientMotion.coordinateSpaceName))
                let pose = BrowserTransientMotion.pose(
                    for: motionState, frame: frame, containerSize: size,
                    at: date, reduceMotion: shouldReduceMotion, pace: pace)
                return
                    card
                    .scaleEffect(pose.scale, anchor: .center)
                    .offset(x: pose.center.x - frame.midX, y: pose.center.y - frame.midY)
                    .opacity(pose.opacity)
            }
        }
        .task(id: motionState?.releasedAt) {
            guard let releasedAt = motionState?.releasedAt else { return }
            let remaining = BrowserTransientMotion.settledAt(releasedAt, pace: pace).timeIntervalSinceNow
            if remaining > 0 {
                do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            }
            settledRelease = releasedAt
        }
    }
}

/// Shared scale and position springs for the held card and its release.
enum BrowserTransientMotion {
    static let coordinateSpaceName = "crest-transient-surface"
    private static let springBounce = 0.16
    private static let returnScale = 0.005
    private static let minimumScale = 0.001
    private static let framesPerSecond = 120.0
    /// The shortest time between two frames of a settling card.
    static let frameInterval = 1 / framesPerSecond

    static func pose(
        for state: BrowserPeekMotionState?, frame: CGRect, containerSize: CGSize,
        at date: Date, reduceMotion: Bool, pace: BrowserPeekPace
    ) -> Pose {
        guard let state, !reduceMotion, !pace.snaps else {
            return Pose(center: CGPoint(x: frame.midX, y: frame.midY), scale: 1, opacity: 1)
        }
        let initial =
            state.startsAtRest
            ? CGPoint(x: frame.midX, y: frame.midY)
            : CGPoint(x: state.location.x * containerSize.width, y: state.location.y * containerSize.height)
        guard let releasedAt = state.releasedAt else {
            return Pose(center: initial, scale: state.scale, opacity: 1)
        }
        let elapsed = max(0, date.timeIntervalSince(releasedAt))
        let target =
            state.returnsToSource
            ? CGPoint(x: state.origin.x * containerSize.width, y: state.origin.y * containerSize.height)
            : CGPoint(x: frame.midX, y: frame.midY)
        let targetScale = state.returnsToSource ? returnScale : 1.0
        guard elapsed < pace.settlingDuration else {
            return Pose(center: target, scale: targetScale, opacity: state.returnsToSource ? 0 : 1)
        }
        let spring = Spring(duration: pace.springDuration, bounce: springBounce)
        let x =
            initial.x
            + spring.value(
                target: target.x - initial.x,
                initialVelocity: state.velocity.width * containerSize.width, time: elapsed)
        let y =
            initial.y
            + spring.value(
                target: target.y - initial.y,
                initialVelocity: state.velocity.height * containerSize.height, time: elapsed)
        let scale = BrowserTransientMotion.scale(for: state, at: date, pace: pace)
        return Pose(
            center: CGPoint(x: x, y: y), scale: max(minimumScale, scale),
            opacity: state.returnsToSource ? max(0, 1 - elapsed / pace.returnFadeDuration) : 1)
    }

    struct Pose: Sendable {
        let center: CGPoint
        let scale: Double
        let opacity: Double
    }

    /// When the spring of a card released at `releasedAt` comes to rest.
    static func settledAt(_ releasedAt: Date, pace: BrowserPeekPace) -> Date {
        releasedAt.addingTimeInterval(pace.settlingDuration)
    }

    /// Whether a card in `state` is still springing at `date`: released, not
    /// yet at rest, and moving at all.
    static func isSettling(
        _ state: BrowserPeekMotionState?, at date: Date, reduceMotion: Bool, pace: BrowserPeekPace
    ) -> Bool {
        guard !reduceMotion, !pace.snaps, let releasedAt = state?.releasedAt else { return false }
        return date < settledAt(releasedAt, pace: pace)
    }

    /// How far something that moves in step with a card has come at `date`,
    /// and how fast it moves, on the card's own spring from `origin` to
    /// `target`.
    static func travel(
        from origin: Double, velocity: Double, to target: Double, since start: Date, at date: Date,
        pace: BrowserPeekPace
    ) -> (progress: Double, velocity: Double) {
        let elapsed = max(0, date.timeIntervalSince(start))
        guard elapsed < pace.settlingDuration, !pace.snaps else { return (target, 0) }
        let spring = Spring(duration: pace.springDuration, bounce: springBounce)
        return (
            origin + spring.value(target: target - origin, initialVelocity: velocity, time: elapsed),
            spring.velocity(target: target - origin, initialVelocity: velocity, time: elapsed)
        )
    }

    static func scale(for state: BrowserPeekMotionState, at date: Date, pace: BrowserPeekPace) -> Double {
        guard let releasedAt = state.releasedAt else { return state.scale }
        let elapsed = max(0, date.timeIntervalSince(releasedAt))
        let target = state.returnsToSource ? returnScale : 1.0
        guard elapsed < pace.settlingDuration, !pace.snaps else { return target }
        return state.scale
            + Spring(duration: pace.springDuration, bounce: springBounce).value(
                target: target - state.scale, initialVelocity: state.scaleVelocity, time: elapsed)
    }

}

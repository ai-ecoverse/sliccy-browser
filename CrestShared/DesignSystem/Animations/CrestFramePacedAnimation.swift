import SwiftUI

/// An animation that moves on by at most one frame's worth each time it is
/// drawn. A change that lays the whole window out takes many frames to draw,
/// and an animation that began with it is well under way by the next one. This
/// one goes on from where it was last seen, and ends that much later.
struct CrestFramePacedAnimation: CustomAnimation {
    // MARK: - Types

    /// How far into the animation it was last asked for, and how much of that
    /// it has played.
    private struct Clock: AnimationStateKey {
        static var defaultValue: Clock { Clock() }

        var asked: TimeInterval = 0
        var played: TimeInterval = 0
    }

    // MARK: - Static Variables

    /// The most one frame plays: a frame of a 60 Hz display.
    private static let longestFrame: TimeInterval = 1 / 60

    // MARK: - Variables

    let base: Animation

    // MARK: - Actions - Playing

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        var clock = context.state[Clock.self]
        clock.played += min(max(time - clock.asked, 0), Self.longestFrame)
        clock.asked = time
        context.state[Clock.self] = clock
        return base.animate(value: value, time: clock.played, context: &context)
    }
}

extension Animation {
    /// This animation, moving on by at most one frame's worth each time it is
    /// drawn.
    var framePaced: Animation { Animation(CrestFramePacedAnimation(base: self)) }
}

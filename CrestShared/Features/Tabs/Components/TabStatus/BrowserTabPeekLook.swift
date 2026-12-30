import SwiftUI

/// How a tab's favicon shows the tab's Peek: which Peek, and how the two icons
/// stand once the peeked site's has come forward.
struct BrowserTabPeekLook: Equatable {
    // MARK: - Variables

    let peek: BrowserTabPeek
    let arrangement: BrowserTabPeekArrangement
    /// The Space's color, which stands in for the peeked site's until its icon
    /// is known.
    let tint: Color

    // MARK: - Actions - Posing

    /// How both icons stand at `date`. With Reduce Motion each stands where it
    /// rests, and only fades.
    func moment(at date: Date, pace: BrowserPeekPace, reduceMotion: Bool) -> BrowserTabPeekMoment {
        let progress = peek.progress(at: date, pace: pace)
        if reduceMotion {
            let still = arrangement.stillPoses(at: progress)
            return BrowserTabPeekMoment(own: still.back, card: still.front, isCardInFront: true)
        }
        return BrowserTabPeekMoment(
            own: arrangement.backPose(at: progress), card: arrangement.frontPose(at: progress),
            isCardInFront: arrangement.isInFront(at: progress))
    }
}

/// How the tab's own icon and the peeked site's card stand at one moment.
struct BrowserTabPeekMoment {
    let own: BrowserTabPeekArrangement.Pose
    let card: BrowserTabPeekArrangement.Pose
    let isCardInFront: Bool
}

/// How a tab's own icon and the peeked site's stand together at rest, and the
/// way there. Every measure is a share of the favicon's size.
struct BrowserTabPeekArrangement: Equatable {
    // MARK: - Types

    /// How one of the two icons stands at a moment.
    struct Pose: Equatable {
        var scale: CGFloat
        var offset: CGSize
        var opacity: Double = 1
        var angle: Double = 0

        init(scale: CGFloat, offset: CGSize, opacity: Double = 1, angle: Double = 0) {
            self.scale = scale
            self.offset = offset
            self.opacity = opacity
            self.angle = angle
        }

        /// The pose the core gives every platform.
        init(_ pose: DesignTabPeekPose) {
            self.init(
                scale: pose.scale, offset: CGSize(width: pose.x, height: pose.y), opacity: pose.opacity,
                angle: pose.angle)
        }
    }

    // MARK: - Static Variables

    /// Two cards of nearly one size, the peeked site's in front.
    static let cards = Self(front: Pose(.front), back: Pose(.back))
    /// The peeked site's icon in the place of the tab's own, for a person who
    /// has statuses replace icons.
    static let replacing = Self(front: Pose(.replacingFront), back: Pose(.replacingBack))

    // MARK: - Variables

    let front: Pose
    let back: Pose

    // MARK: - Actions - Choosing

    static func shown(replacingIcon: Bool) -> Self { replacingIcon ? .replacing : .cards }

    // MARK: - Actions - Posing

    /// Whether the peeked site's icon stands in front `progress` of the way.
    func isInFront(at progress: Double) -> Bool { progress >= DesignTabPeekPose.crossing }

    /// The peeked site's icon `progress` of the way: up out from behind the
    /// tab's own, then forward and down onto it.
    func frontPose(at progress: Double) -> Pose {
        let way = max(0, progress)
        let lift = -DesignTabPeekPose.rise * sin(.pi * min(1, way))
        let crossing = DesignTabPeekPose.crossing
        let hidden = DesignTabPeekPose.hiddenScale
        let clear = DesignTabPeekPose.clearScale
        let size =
            way < crossing
            ? hidden + (clear - hidden) * way / crossing
            : clear + (front.scale - clear) * (way - crossing) / (1 - crossing)
        return Pose(
            scale: size,
            offset: CGSize(width: front.offset.width * way, height: front.offset.height * way + lift),
            opacity: min(1, way / DesignTabPeekPose.fadeShare))
    }

    /// The tab's own icon `progress` of the way: down and back.
    func backPose(at progress: Double) -> Pose {
        Pose(
            scale: 1 + (back.scale - 1) * progress,
            offset: CGSize(width: back.offset.width * progress, height: back.offset.height * progress),
            opacity: 1 + (back.opacity - 1) * min(1, max(0, progress)), angle: back.angle * progress)
    }

    /// Both icons with Reduce Motion: each where it rests, fading in.
    func stillPoses(at progress: Double) -> (front: Pose, back: Pose) {
        var shown = front
        shown.opacity = min(1, max(0, progress))
        // The spring swings a little past either end, so nearly none is none.
        return (shown, backPose(at: progress > DesignTabPeekPose.stillness ? 1 : 0))
    }
}

extension View {
    /// Stands an icon of `size` in `pose`.
    func posed(_ pose: BrowserTabPeekArrangement.Pose, size: CGFloat) -> some View {
        rotationEffect(.degrees(pose.angle))
            .scaleEffect(pose.scale)
            .offset(x: pose.offset.width * size, y: pose.offset.height * size)
            .opacity(pose.opacity)
    }
}

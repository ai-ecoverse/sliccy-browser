import CoreGraphics
import Foundation

/// Where the window draws the layout's pieces, as the system reports it.
/// Nothing observes it, so a frame that changes never draws anything again. A
/// piece can be drawn more than once, on the pages of the Spaces on either
/// side or while it moves between two places, so each view's frame is kept
/// apart.
@MainActor
final class MobileLayoutFrames {
    // MARK: - Types

    /// One view of a piece, and where it is.
    private struct Drawn {
        let view: UUID
        let frame: CGRect
    }

    // MARK: - Variables

    private var frames: [UUID: [Drawn]] = [:]

    // MARK: - Actions

    /// Keeps where `view` draws `piece`, or forgets it where it no longer
    /// does.
    func keep(_ frame: CGRect?, of piece: UUID, in view: UUID) {
        var drawn = frames[piece, default: []].filter { $0.view != view }
        if let frame { drawn.append(Drawn(view: view, frame: frame)) }
        frames[piece] = drawn
    }

    func clear() {
        frames = [:]
    }

    // MARK: - Actions - Reading

    /// Every frame `piece` is drawn at, the latest last.
    func all(of piece: UUID) -> [CGRect] {
        frames[piece, default: []].map(\.frame)
    }

    /// Where each piece of `map` stands on `ground`, as the window reads.
    func standing(in map: MobileLayoutMap, on ground: MobileLayoutGround) -> MobileLayoutStanding {
        var (standing, held): ([UUID: CGRect], [UUID: CGRect]) = ([:], [:])
        for edge in LayoutEdge.all {
            for entry in map.lines(along: edge).flatMap(\.entries) {
                standing[entry.id] = ground.frame(among: all(of: entry.id), along: edge)
                for button in entry.piece?.holds ?? [] {
                    held[button.id] = ground.frame(among: all(of: button.id), along: edge)
                }
            }
        }
        return MobileLayoutStanding(frames: standing, heldFrames: held)
    }
}

/// Where the pieces of a layout stood at one moment.
struct MobileLayoutStanding {
    // MARK: - Static Variables

    /// How far outside a piece a finger still means it.
    private static let slop: CGFloat = 10

    // MARK: - Variables

    let frames: [UUID: CGRect]
    /// Where the buttons the address field holds stand in it, which are part
    /// of the field to a finger that picks or lifts it.
    let heldFrames: [UUID: CGRect]

    // MARK: - Actions - Reading

    /// The piece at `point`: the nearest, and of those the smallest.
    func piece(at point: CGPoint) -> UUID? {
        frames
            .map { (id: $0.key, away: $0.value.distance(to: point), area: $0.value.width * $0.value.height) }
            .filter { $0.away <= Self.slop }
            .min { ($0.away, $0.area) < ($1.away, $1.area) }?.id
    }
}

extension MobileLayoutGround {
    // MARK: - Actions - Finding

    /// The latest of `frames`, as the system reported them, that stands along
    /// `edge`, as the window reads.
    func frame(among frames: [CGRect], along edge: LayoutEdge) -> CGRect? {
        let room = room(of: edge)
        return frames.map(reading).last { room.contains(CGPoint(x: $0.midX, y: $0.midY)) }
    }
}

extension CGRect {
    // MARK: - Actions - Measuring

    /// How far `point` lies outside the rectangle, or nothing inside it.
    fileprivate func distance(to point: CGPoint) -> CGFloat {
        hypot(max(minX - point.x, 0, point.x - maxX), max(minY - point.y, 0, point.y - maxY))
    }
}

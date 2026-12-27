import CoreGraphics
import Foundation

/// The line between two pieces that grow beside each other in the layout
/// editor, across a row or down one side on lines of their own, which a drag
/// moves to set how they split the room they share, snapping to quarters
/// and thirds.
@MainActor
struct BrowserLayoutEditorShareLine: Equatable {
    // MARK: - Static Variables

    /// How thick the line draws, and how far either side of it a press
    /// takes it.
    static let thickness: CGFloat = 3
    static let reach: CGFloat = 5
    /// How much of the room between the pieces the line runs along.
    private static let lengthShare: CGFloat = 0.5

    // MARK: - Variables

    /// The piece before the line and the one after it.
    let first: BrowserLayoutPlacement
    let second: BrowserLayoutPlacement
    /// Whether they stand across a row, the line upright between them.
    let isAcross: Bool

    /// How they split their room now.
    var share: LayoutShare {
        .of(first.piece.weight, otherWeight: second.piece.weight)
    }

    /// Where the line draws: in the middle of the room between the pieces,
    /// along half of the length they face each other across.
    var rect: CGRect {
        let room = room
        if isAcross {
            let length = room.height * Self.lengthShare
            return CGRect(
                x: room.midX - Self.thickness / 2, y: room.midY - length / 2, width: Self.thickness, height: length)
        }
        let length = room.width * Self.lengthShare
        return CGRect(
            x: room.midX - length / 2, y: room.midY - Self.thickness / 2, width: length, height: Self.thickness)
    }

    /// Where a press takes the line: `reach` either side of it, along all the
    /// room between the pieces.
    func hitRect(reach: CGFloat = Self.reach) -> CGRect {
        let room = room
        return isAcross
            ? CGRect(x: room.midX - reach, y: room.minY, width: 2 * reach, height: room.height)
            : CGRect(x: room.minX, y: room.midY - reach, width: room.width, height: 2 * reach)
    }

    /// The room between the two pieces, as long as they face each other.
    private var room: CGRect {
        let (a, b) = (first.frame, second.frame)
        if isAcross {
            let top = max(a.minY, b.minY)
            return CGRect(x: a.maxX, y: top, width: max(0, b.minX - a.maxX), height: min(a.maxY, b.maxY) - top)
        }
        let left = max(a.minX, b.minX)
        return CGRect(x: left, y: a.maxY, width: min(a.maxX, b.maxX) - left, height: max(0, b.minY - a.maxY))
    }

    // MARK: - Actions - Reading

    /// The share a drag of the line to `point` sets: the part of the two
    /// pieces' run that lies before it, snapped.
    func share(at point: CGPoint) -> LayoutShare {
        let (start, end, at) =
            isAcross
            ? (first.frame.minX, second.frame.maxX, point.x) : (first.frame.minY, second.frame.maxY, point.y)
        return .nearest(Double((at - start) / max(end - start, 1)))
    }

    /// The line between the two pieces that grow where the piece `id`
    /// stands, it one of them: the only two across its row, side by side,
    /// or the only two down its side, one above the other with nothing
    /// between.
    static func line(in placements: [BrowserLayoutPlacement], for id: UUID) -> Self? {
        guard let placement = placements.first(where: { $0.piece.id == id }), placement.piece.grows else { return nil }
        let isAcross = placement.form.isAcross
        let growers = placements.filter { other in
            guard other.piece.grows, other.form.isAcross == isAcross else { return false }
            return isAcross
                ? other.piece.kind.controlUnits == nil && other.reach == placement.reach
                : other.form == .column && other.piece.growsDownSide
                    && sharesColumns(other.frame, placement.frame)
        }
        guard growers.count == 2 else { return nil }
        let ordered = growers.sorted { isAcross ? $0.frame.minX < $1.frame.minX : $0.frame.minY < $1.frame.minY }
        let (first, second) = (ordered[0], ordered[1])
        let between = placements.contains { other in
            guard other.piece.id != first.piece.id, other.piece.id != second.piece.id else { return false }
            return isAcross
                ? other.reach == placement.reach && other.frame.minX >= first.frame.maxX - 0.5
                    && other.frame.maxX <= second.frame.minX + 0.5
                : sharesColumns(other.frame, first.frame) && other.frame.minY >= first.frame.maxY - 0.5
                    && other.frame.maxY <= second.frame.minY + 0.5
        }
        guard !between, isAcross || second.frame.minY >= first.frame.maxY else { return nil }
        return Self(first: first, second: second, isAcross: isAcross)
    }

    /// Whether `a` and `b` stand over any of the same width.
    private static func sharesColumns(_ a: CGRect, _ b: CGRect) -> Bool {
        a.minX < b.maxX && b.minX < a.maxX
    }
}

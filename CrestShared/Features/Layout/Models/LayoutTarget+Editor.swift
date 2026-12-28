import Foundation

extension LayoutTarget {
    // MARK: - Static Variables

    /// The tray, which takes the piece out of the layout.
    static let tray = LayoutTarget.layoutTrayTarget(LayoutTrayTarget())

    // MARK: - Variables

    /// The button or the group the target puts buttons in with, or nil for any
    /// other.
    var group: UUID? {
        guard case .layoutGroupTarget(let target) = self else { return nil }
        return target.pieceID
    }

    // MARK: - Actions - Making

    /// Down the side along `edge`'s column, before the item at `index`, on a
    /// line of its own with its leading edge at `column` where it names one.
    static func column(_ edge: LayoutEdge, index: Int, column: Int? = nil) -> LayoutTarget {
        .layoutColumnTarget(LayoutColumnTarget(edge: edge, index: index, column: column))
    }

    /// Into the row `rowID` along `edge`, before the piece at `index`.
    static func row(_ edge: LayoutEdge, rowID: UUID, index: Int) -> LayoutTarget {
        .layoutRowTarget(LayoutRowTarget(edge: edge, rowID: rowID, index: index))
    }

    /// The edge along `edge`, opened to hold the piece while it is closed, and
    /// after all it holds while it is open.
    static func openEdge(_ edge: LayoutEdge) -> LayoutTarget {
        .layoutOpenEdgeTarget(LayoutOpenEdgeTarget(edge: edge))
    }

    /// The corner `corner`, made one of its own if it isn't, before the
    /// piece at `index`.
    static func corner(_ corner: LayoutCorner, index: Int) -> LayoutTarget {
        .layoutCornerTarget(LayoutCornerTarget(corner: corner, index: index))
    }

    /// In the group `piece` drawn at `frame` in a picture of it: the spot the
    /// core opens there for `carried` with the pointer at `point`, having last
    /// aimed at `last`. Nil where it goes beside it.
    @MainActor static func group(
        with piece: LayoutPiece, for carried: LayoutPiece, drawnAt frame: CGRect, at point: CGPoint,
        after last: LayoutTarget?, asking core: CrestCore
    ) -> LayoutTarget? {
        let previous: LayoutGroupTarget? = if case .layoutGroupTarget(let target) = last { target } else { nil }
        // The picture counts from the leading edge, whichever that is.
        let aim = AimLayoutGroup(
            piece: piece, frame: LayoutFrame(frame), form: .row, sharesBar: false, dragged: carried,
            pointer: CarryPoint(point), readsRightToLeft: false, previous: previous)
        return (try? core.query(aim))?.target.map(LayoutTarget.layoutGroupTarget)
    }
}

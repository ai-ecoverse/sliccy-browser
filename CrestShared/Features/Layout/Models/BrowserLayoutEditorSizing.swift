import CoreGraphics

/// What a piece's grabber dragged to a point makes of the piece in the layout
/// editor: along its run in whole columns across a row or cells down a side,
/// growing into what is left once dragged past its largest size or to the end
/// of its row or column; and across a wide side in whole columns, taking the
/// width it is left once it reaches the side's end, or from its trailing edge
/// back, leaving the columns before it empty.
struct BrowserLayoutEditorSizing {
    // MARK: - Static Variables

    /// How far a piece's edge gives past its least before it stops, which
    /// it springs back from on release.
    private static let limitGive: CGFloat = 4

    // MARK: - Variables

    /// The piece at the size it shows: for one whose edge follows the
    /// grabber, with each row the edge has reached.
    private(set) var shown: LayoutPiece
    /// The piece at the size it keeps if let go.
    private(set) var kept: LayoutPiece
    /// How long a piece whose edge follows the grabber stands, between its
    /// least and largest sizes; nil for one that stands at the size it shows.
    private(set) var length: CGFloat?
    /// Whether the grabber is dragged past the piece's least.
    private(set) var isAtLimit = false

    // MARK: - Initializers

    /// The piece at `placement` sized by `grip` to reach `point` from its
    /// leading or top edge, the grabber pressed `offset` past the end of its
    /// run, where a button is `unit` across.
    init(
        _ placement: BrowserLayoutPlacement, by grip: BrowserLayoutEditorGrip, to point: CGPoint, offset: CGFloat,
        unit: CGFloat
    ) {
        shown = placement.piece
        kept = placement.piece
        if grip.sizesRun, let span = placement.span {
            sizeRun(of: placement, within: span, to: point, offset: offset, unit: unit)
        }
        if grip.sizesColumns, let grid = placement.grid {
            sizeColumns(of: placement, on: grid, fromLeading: grip.isLeading, to: point)
        }
    }

    // MARK: - Actions - Sizing

    private mutating func sizeRun(
        of placement: BrowserLayoutPlacement, within span: LayoutSpan, to point: CGPoint, offset: CGFloat, unit: CGFloat
    ) {
        let isAcross = placement.form.isAcross
        let extent = (isAcross ? point.x - placement.frame.minX : point.y - placement.frame.minY) - offset
        let reached = placement.units(in: extent)
        let (least, most) = (Int(span.minimum), Int(span.maximum))
        let units = min(max(Int(reached.rounded()), least), most)
        isAtLimit = reached < CGFloat(least) - 0.5
        let end = isAcross ? placement.reach.maxX : placement.reach.maxY
        let reachesEnd = (isAcross ? point.x : point.y) >= end - unit / 2
        let largest = placement.length(of: most)
        let grows = span.grows && (extent >= largest + unit / 2 || reachesEnd)
        kept = kept.sized(units: units, grows: grows)
        guard placement.followsGrabber, !grows else {
            shown = kept
            return
        }
        // Below its least the edge gives a little, then stops.
        let length = min(max(extent, placement.length(of: least) - Self.limitGive), largest)
        let crossed = min(max(Int((placement.units(in: length) - 0.01).rounded(.up)), least), most)
        shown = shown.sized(units: crossed, grows: false)
        self.length = length
    }

    private mutating func sizeColumns(
        of placement: BrowserLayoutPlacement, on grid: BrowserLayoutGrid, fromLeading: Bool, to point: CGPoint
    ) {
        if fromLeading, let leading = placement.leadingColumns {
            // The leading edge snaps to a column's start, the trailing kept.
            let origin = placement.frame.minX - CGFloat(placement.firstColumn) * grid.pitch
            let reached = (point.x - origin) / grid.pitch
            let first = min(max(Int(reached.rounded()), leading.lowerBound), leading.upperBound)
            isAtLimit = isAtLimit || reached > CGFloat(leading.upperBound) + 0.5
            let end = placement.firstColumn + placement.columnCount
            size(breadth: placement.piece.breadth == 0 ? 0 : end - first, lead: first - leading.lowerBound)
        } else if let columns = placement.columns {
            let reached = (point.x - placement.frame.minX + grid.gap) / grid.pitch
            isAtLimit = isAtLimit || reached < CGFloat(columns.lowerBound) - 0.5
            // One that reaches the side's far end takes what it is left,
            // as the core keeps it.
            size(breadth: min(max(Int(reached.rounded()), columns.lowerBound), columns.upperBound), lead: nil)
        }
    }

    private mutating func size(breadth: Int, lead: Int?) {
        shown = shown.sized(breadth: breadth, lead: lead)
        kept = kept.sized(breadth: breadth, lead: lead)
    }
}

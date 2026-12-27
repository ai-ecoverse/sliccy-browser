import SwiftUI

/// One piece where the layout editor draws it, in the editor's coordinates,
/// as the core stands it there.
struct BrowserLayoutPlacement: Equatable {
    let piece: LayoutPiece
    /// How the core stands the piece.
    private let standing: StandingPiece
    /// How the piece stands there.
    let form: BrowserLayoutPieceForm
    let frame: CGRect
    /// The room the piece's row or column spans, which a piece that
    /// grows fills.
    let reach: CGRect

    /// Down a wide side, the side's columns, the first the piece stands
    /// over counting from zero.
    var grid: BrowserLayoutGrid? { form == .column ? BrowserLayoutGrid(standing.grid) : nil }
    /// Across a bar or a row, the columns it stands on, which what the
    /// piece draws stands on too; nil anywhere else.
    var line: BrowserLayoutGrid? { form.isAcross ? BrowserLayoutGrid(standing.grid) : nil }
    var firstColumn: Int { standing.firstColumn }
    /// How many of the side's columns the piece stands over.
    var columnCount: Int { standing.columns }
    /// How many rows of a bar the piece's cells stand in: both where it
    /// takes them.
    var lines: Int { standing.lines }
    /// Whether the piece stands in one of a bar's two rows.
    var sharesBar: Bool { standing.sharesBar }
    /// How the piece sizes there: the units it may take, the steps its
    /// grabber snaps to, the columns it may take across a wide side, and
    /// the pins it holds.
    private var resizing: LayoutResizing { standing.resizing }

    /// The buttons of a group, each where the group draws it; none for
    /// any other piece.
    var buttons: [(button: LayoutPiece, frame: CGRect)] {
        piece.buttons.compactMap { button in self.button(button.id).map { (button, $0) } }
    }

    /// Where the piece draws the button `id`, one of a group or one an
    /// address field holds, or nil where it draws none.
    func button(_ id: UUID) -> CGRect? {
        standing.buttons.first { $0.cellID == id }?.frame.rect
    }

    /// The buttons an address field draws.
    var held: [(button: LayoutHeldButton, frame: CGRect)] {
        (piece.holds ?? []).compactMap { held in button(held.id).map { (held, $0) } }
    }

    init(_ piece: LayoutPiece, standing: StandingPiece) {
        self.piece = piece
        self.standing = standing
        form =
            standing.form.isRail ? .rail : !standing.form.isAcross ? .column : standing.inSide ? .row : .bar
        frame = standing.frame.rect
        reach = standing.reach.rect
    }

    /// The units the piece may take where it stands, along its row, down
    /// a rail, or down a wide side for a piece that may grow there, and
    /// whether it may grow; nil where it draws its own height.
    var span: LayoutSpan? { resizing.span }

    /// Down a wide side, the columns the piece may take across it; nil
    /// where it takes no other width.
    var columns: ClosedRange<Int>? {
        guard let least = resizing.leastColumns, let most = resizing.mostColumns else { return nil }
        return least...most
    }

    /// Down a wide side, the columns the piece's leading edge may stand
    /// at, its trailing edge kept; nil where that edge doesn't move.
    var leadingColumns: ClosedRange<Int>? {
        guard let earliest = resizing.earliestColumn, let latest = resizing.latestColumn else { return nil }
        return earliest...latest
    }

    /// Whether the piece's edge follows its grabber while it is sized,
    /// each row it crosses showing as far as the edge has reached,
    /// rather than standing at each size it snaps to.
    var followsGrabber: Bool { resizing.followsGrabber }

    /// How long the piece stands along its run at `units`.
    func length(of units: Int) -> CGFloat {
        CGFloat(resizing.margin + Double(units) * resizing.pitch - resizing.gap)
    }

    /// How many units, a part of one included, a run `length` long
    /// holds.
    func units(in length: CGFloat) -> CGFloat {
        (length - CGFloat(resizing.margin) + CGFloat(resizing.gap)) / CGFloat(resizing.pitch)
    }

    /// How many units the piece stands at along its run: its size, or
    /// more where the pins it holds take more, and no more than a Space
    /// has pins for, which its size may ask once its rows hold more.
    var standingUnits: Int {
        let stands = max(Int(piece.units), Int(units(in: form.isAcross ? frame.width : frame.height).rounded()))
        return min(stands, max(Int(span?.maximum ?? .max), 1))
    }

    /// Whether the piece holds the Space's pins, which may stand it
    /// larger than its size.
    var holdsPins: Bool {
        piece.kind.role.holdsPins
    }
}

import SwiftUI

/// Where the layout editor draws each piece of a layout, in the
/// editor's coordinates, as the core stands them there.
@MainActor
struct BrowserLayoutEditorFrames {
    // MARK: - Types

    typealias Placement = BrowserLayoutPlacement

    /// A piece whose edge follows its grabber while it is sized: it stands
    /// `length` long down its side, whatever its units hold.
    struct Stretch: Equatable {
        let id: UUID
        let length: CGFloat
    }

    // MARK: - Variables

    /// Every piece in sight, in the order the editor draws them.
    let placements: [Placement]
    /// Where the piece being carried would land: its own place, or the room
    /// its buttons take in the group they went in with. Nil where nothing is
    /// carried or an address field takes it.
    let landing: CGRect?
    /// The grip that moves each group whole, where the canvas has room for
    /// one.
    private let grips: [StandingGrip]
    /// What the core stands them by, or nil before the editor draws.
    private let facts: BrowserLayoutEditorFacts?

    // MARK: - Initializers

    /// The frames of an editor that has drawn nothing yet.
    init() {
        placements = []
        landing = nil
        grips = []
        facts = nil
    }

    /// Where the editor draws `layout`, as `standing` says the core stands it
    /// by `facts`.
    init(of layout: DeviceLayout, standing: StandingLayout?, facts: BrowserLayoutEditorFacts) {
        let items = layout.regions.flatMap(\.items) + layout.corners.flatMap(\.items)
        let byID = Dictionary(
            items.flatMap(BrowserLayoutPlan.pieces).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        placements = (standing?.pieces ?? []).filter { !$0.isFolded }.compactMap { standing in
            byID[standing.id].map { Placement($0, standing: standing) }
        }
        landing = standing?.landing?.rect
        grips = standing?.grips ?? []
        self.facts = facts
    }

    // MARK: - Actions - Reading

    /// The piece drawn at `point`, the smallest where two meet.
    func placement(at point: CGPoint) -> Placement? {
        placements.filter { $0.frame.contains(point) }.min { $0.frame.width < $1.frame.width }
    }

    func placement(of id: UUID) -> Placement? {
        placements.first { $0.piece.id == id }
    }

    // MARK: - Actions - Held Buttons

    /// The button an address field drawn here holds at `point`, and the field.
    func heldButton(at point: CGPoint) -> (field: Placement, held: LayoutHeldButton)? {
        guard let field = placement(at: point),
            let button = field.held.first(where: { $0.frame.contains(point) })
        else { return nil }
        return (field, button.button)
    }

    // MARK: - Actions - Groups

    /// The buttons of the group `piece` drawn away from the layout at `frame`,
    /// as it would stand in `form` across `lines` of a bar's rows, one of two
    /// where it `sharesBar`; none for any other piece.
    func buttons(
        of piece: LayoutPiece, form: BrowserLayoutPieceForm, in frame: CGRect, lines: Int, sharesBar: Bool
    ) -> [(button: LayoutPiece, frame: CGRect)] {
        guard let facts, piece.isGroup, !piece.buttons.isEmpty, let columns = piece.controlColumns else { return [] }
        let sizing = sizingFacts(
            form: form, grid: BrowserLayoutGrid(piece: frame.width, across: columns), spansRows: lines > 1,
            sharesBar: sharesBar, drawing: facts.window.drawing)
        let places = try? facts.core.query(PlaceActions(piece: piece, facts: sizing, hidden: [], band: 0))
        return piece.buttons.compactMap { button in
            places?.places.first { $0.cellID == button.id }
                .map { (button, $0.frame.rect.offsetBy(dx: frame.minX, dy: frame.minY)) }
        }
    }

    /// Where the grip that moves `group` whole draws, where a press takes it,
    /// and the way there, which keeps the grip on show while the pointer
    /// crosses it; nil where the canvas has no room for it.
    func moveGrip(of group: Placement) -> (frame: CGRect, hitRect: CGRect, way: CGRect)? {
        grips.first { $0.pieceID == group.piece.id }.map { ($0.frame.rect, $0.hitFrame.rect, $0.way.rect) }
    }

    /// Where a group or an address field drawn here draws the button `id`, or
    /// nil where none holds it.
    func button(_ id: UUID) -> CGRect? {
        placements.lazy.compactMap { $0.button(id) }.first
    }

    /// The button of `group` drawn next to its button `id` across it where
    /// `isAcross`, or down it, toward its start when `backwards`; nil at its
    /// end that way.
    func button(beside id: UUID, in group: Placement, backwards: Bool, isAcross: Bool) -> UUID? {
        let buttons = group.buttons
        guard let stood = buttons.first(where: { $0.button.id == id })?.frame else { return nil }
        let beside = buttons.compactMap { button, frame -> (id: UUID, distance: CGFloat)? in
            let (first, last) = backwards ? (frame, stood) : (stood, frame)
            let gap = isAcross ? last.minX - first.maxX : last.minY - first.maxY
            // Less than none where one stands level with the other.
            guard button.id != id, gap > -0.5 else { return nil }
            return (button.id, gap + abs(isAcross ? frame.midY - stood.midY : frame.midX - stood.midX))
        }
        return beside.min { $0.distance < $1.distance }?.id
    }

    /// How tall `piece` rests across a bar, where it stands in none: as the
    /// core stands a group's buttons together, and a cell for any other.
    func restingHeight(of piece: LayoutPiece) -> CGFloat {
        guard piece.isGroup, let facts else { return BrowserLayoutPlan.unit }
        let sizing = sizingFacts(
            form: .bar, grid: .standard, spansRows: false, sharesBar: false, drawing: facts.window.drawing)
        let height = try? facts.core.query(MeasureSizing(piece: piece, facts: sizing)).fixedHeight
        return height.map { CGFloat($0) } ?? BrowserLayoutPlan.unit
    }

    private func sizingFacts(
        form: BrowserLayoutPieceForm, grid: BrowserLayoutGrid, spansRows: Bool, sharesBar: Bool,
        drawing: LayoutDrawingFacts
    ) -> LayoutSizingFacts {
        LayoutSizingFacts(
            form: form.layoutForm, isHeld: false, grid: grid.facts, spansRows: spansRows, sharesBar: sharesBar,
            inSide: form.isInSide, inEditor: true, pinReach: nil, drawing: drawing)
    }
}

extension BrowserLayoutPlacement {
    /// The band the piece stands in, whose depth the editor, where no
    /// button takes a press, has no use for.
    var band: BrowserLayoutBand { BrowserLayoutBand(depth: 0, sharesBar: sharesBar) }
}

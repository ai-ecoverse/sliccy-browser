import SwiftUI

// MARK: - Types

/// What a component's renderer draws within: the piece, how it stands where
/// it is placed, the window it draws in, and what its host measures of the
/// room the piece takes.
struct BrowserLayoutComponentSlot {
    let piece: LayoutPiece
    let form: BrowserLayoutPieceForm
    let context: BrowserLayoutPieceContext
    /// The columns the piece stands on: its side's, or the sidebar's carried
    /// across a bar.
    let grid: BrowserLayoutGrid
    /// The plate a control's button fills: its columns across a row or a
    /// bar, a cell tall, and a cell down a rail.
    let plate: CGSize
    /// How many rows of cells the piece's pins stand in across a bar: both
    /// of a two-row bar's where it takes them, and one anywhere else.
    let lines: Int
    /// How many of a wide side's columns the piece takes.
    let columns: Int
    /// Whether the piece takes both rows of a two-row bar.
    let spansRows: Bool
    /// Where each button the piece is stands and takes a press, in order,
    /// without those its run leaves out.
    let places: [LayoutActionPlace]
    /// Whether the piece is a button of a group, whose icons stand in
    /// columns.
    var isInGroup = false

    // MARK: - Actions - Buttons

    /// The buttons the piece draws, each with where it stands in the piece.
    var buttons: [(button: LayoutPiece, place: LayoutActionPlace)] {
        let buttons = piece.buttons
        guard piece.isGroup else { return Array(zip(buttons, places)) }
        return places.compactMap { place in buttons.first { $0.id == place.cellID }.map { ($0, place) } }
    }

    /// The slot of one `button` of a group, standing where `place` puts it.
    func holding(_ button: LayoutPiece, at place: LayoutActionPlace) -> BrowserLayoutComponentSlot {
        BrowserLayoutComponentSlot(
            piece: button, form: form, context: context, grid: grid,
            plate: CGSize(width: place.frame.width, height: place.frame.height), lines: lines, columns: columns,
            spansRows: spansRows, places: [place], isInGroup: true)
    }

    /// How far past what the piece's button draws, `size` large in the middle
    /// of its plate, its presses reach: halfway to the button beside it, and
    /// to the edges of the band it stands in. Nil `size` fills the plate.
    func pressReach(past size: CGSize? = nil) -> EdgeInsets {
        guard let place = places.first, places.count == 1 else { return EdgeInsets() }
        let across = size.map { max(0, plate.width - $0.width) / 2 } ?? 0
        let down = size.map { max(0, plate.height - $0.height) / 2 } ?? 0
        let (frame, press) = (place.frame, place.press)
        return EdgeInsets(
            top: CGFloat(frame.y - press.y) + down, leading: CGFloat(frame.x - press.x) + across,
            bottom: CGFloat(press.y + press.height - frame.y - frame.height) + down,
            trailing: CGFloat(press.x + press.width - frame.x - frame.width) + across)
    }
}

/// A piece a row folded into its More menu: what it is, the window its row
/// stands in, and the window's commands a button runs.
struct BrowserLayoutFoldedPiece {
    let part: BrowserLayoutPart
    let context: BrowserLayoutPieceContext
    let commands: BrowserWindowCommands?

    var title: String { String(localized: part.title) }
}

/// One kind of a layout's pieces as the Mac draws it. The core sizes,
/// resizes and moves every piece; a renderer draws its content within the
/// slot its host gives it, in the form it stands in there, does what that
/// content does when it is used, and says what the component adds outside a
/// placed piece: what a row's More menu does for it and its mark in a
/// preset's picture. A component with nothing of one of these leaves it to the defaults.
/// ``BrowserLayoutComponentRegistry`` names the renderer of each role.
protocol BrowserLayoutComponentRenderer: View {
    associatedtype FoldedItem: View = EmptyView
    associatedtype RowMark: View = BrowserLayoutDiagramDot
    associatedtype ColumnMark: View = BrowserLayoutDiagramLine

    /// The renderer of the piece `slot` holds.
    init(slot: BrowserLayoutComponentSlot)

    /// What a row's More menu does for a folded piece of the component.
    @ViewBuilder static func foldedItem(_ folded: BrowserLayoutFoldedPiece) -> FoldedItem

    /// The component's mark across a row of a preset's picture.
    @ViewBuilder static func rowMark() -> RowMark

    /// The component's mark down a wide side of a preset's picture.
    @ViewBuilder static func columnMark() -> ColumnMark
}

extension BrowserLayoutComponentRenderer where FoldedItem == EmptyView {
    /// Nothing to do from a menu.
    static func foldedItem(_ folded: BrowserLayoutFoldedPiece) -> EmptyView { EmptyView() }
}

extension BrowserLayoutComponentRenderer where RowMark == BrowserLayoutDiagramDot {
    /// A dot, as a button's.
    static func rowMark() -> BrowserLayoutDiagramDot { BrowserLayoutDiagramDot() }
}

extension BrowserLayoutComponentRenderer where ColumnMark == BrowserLayoutDiagramLine {
    /// A line across the side.
    static func columnMark() -> BrowserLayoutDiagramLine { BrowserLayoutDiagramLine() }
}

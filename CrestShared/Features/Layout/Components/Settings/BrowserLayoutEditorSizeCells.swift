import SwiftUI

/// The size of the picked piece in the layout editor's settings column, as
/// cells: the columns it takes across, by the rows it takes down. The cells
/// it takes stand in the Space's ink and the pointer previews the size a
/// press would give. A size below the least the piece takes either way is
/// outlined in red as far as the pointer reaches, and a press on it gives
/// the least.
struct BrowserLayoutEditorSizeCells: View {
    // MARK: - Types

    /// A cell, counted from one across and down.
    private struct Cell: Hashable {
        let across: Int
        let down: Int
    }

    /// A cell's look: resting, in the size the pointer previews or in one
    /// the piece refuses, pressed, or taken by the piece.
    private struct CellStyle: ButtonStyle {
        let radius: CGFloat
        let isTaken: Bool
        let isPreviewed: Bool
        let isRefused: Bool

        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .background {
                    if isTaken {
                        shape.fill(.primary)
                    } else {
                        shape.fill(CrestColor.chromeSurface)
                            .overlay { if isPreviewed || configuration.isPressed { shape.fill(CrestColor.selection) } }
                    }
                }
                .overlay {
                    if isRefused {
                        shape.strokeBorder(CrestColor.danger, lineWidth: 1)
                    } else if isPreviewed {
                        shape.strokeBorder(CrestColor.selectedBorder, lineWidth: CrestLayout.hairline)
                    }
                }
                .opacity(isTaken && configuration.isPressed ? 0.8 : 1)
        }
    }

    // MARK: - Static Variables

    private static let height: CGFloat = 20
    /// The same under a finger.
    private static let touchHeight: CGFloat = 36
    /// The most cells across that keep their full gap and corners; past it
    /// they narrow, as a ruler's marks do, so the line still fits.
    private static let roomyCount = 16

    // MARK: - Variables

    /// The sizes the piece may take across and down; the cells reach the
    /// largest of each.
    let across: ClosedRange<Int>
    let down: ClosedRange<Int>
    /// The size the piece has.
    let size: (across: Int, down: Int)
    /// Gives the piece the size picked.
    let pick: (_ across: Int, _ down: Int) -> Void

    @State private var hovered: Cell?
    @Environment(\.browserInteractionCapabilities) private var capabilities

    /// The gap between cells, and how round their corners are: less where
    /// many stand across.
    private var spacing: CGFloat { across.upperBound > Self.roomyCount ? 2 : 4 }
    private var radius: CGFloat { across.upperBound > Self.roomyCount ? 2 : 4 }

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(1...down.upperBound, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(1...across.upperBound, id: \.self) { column in
                        cell(Cell(across: column, down: row))
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Size"))
        .accessibilityValue(down.upperBound > 1 ? Text("\(size.across) by \(size.down)") : Text("\(size.across)"))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1 : -1
            pick(min(max(size.across + step, across.lowerBound), across.upperBound), size.down)
        }
        .accessibilityActions {
            if size.down < down.upperBound {
                Button("Taller") { pick(size.across, size.down + 1) }
            }
            if size.down > down.lowerBound {
                Button("Shorter") { pick(size.across, size.down - 1) }
            }
        }
    }

    private func cell(_ cell: Cell) -> some View {
        let shown = clamped(cell)
        // A size the piece can't take is shown as the pointer has it, in
        // red; one it can, as a press would leave it.
        let isRefusing = hovered.map { clamped($0) != $0 } ?? false
        let reached = hovered.map { cell.across <= $0.across && cell.down <= $0.down } ?? false
        return Button {
            pick(shown.across, shown.down)
        } label: {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: capabilities.supportsTouch ? Self.touchHeight : Self.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(
            CellStyle(
                radius: radius,
                isTaken: cell.across <= size.across && cell.down <= size.down,
                isPreviewed: reached && !isRefusing,
                isRefused: reached && isRefusing)
        )
        .onHover { isInside in
            if isInside {
                hovered = cell
            } else if hovered == cell {
                hovered = nil
            }
        }
    }

    /// `cell` held to the sizes the piece takes.
    private func clamped(_ cell: Cell) -> Cell {
        Cell(
            across: min(max(cell.across, across.lowerBound), across.upperBound),
            down: min(max(cell.down, down.lowerBound), down.upperBound))
    }
}

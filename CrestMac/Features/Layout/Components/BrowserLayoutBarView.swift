import SwiftUI

/// A bar's rows, one above the other.
struct BrowserLayoutBarView: View {
    // MARK: - Variables

    let bar: BrowserLayoutPlan.Bar
    let context: BrowserLayoutPieceContext

    @Environment(\.browserLayoutGrid) private var grid

    // MARK: - Actions - Presentation

    var body: some View {
        let split = bar.split
        HStack(spacing: grid.gap) {
            spanning(split.leading)
            VStack(spacing: BrowserLayoutPlan.rowGap) {
                ForEach(split.rows) { row in
                    BrowserLayoutRow(row: row, form: .bar, context: context)
                        .frame(height: BrowserLayoutPlan.fieldHeight)
                }
            }
            spanning(split.trailing)
        }
        .environment(\.browserLayoutBand, .row(of: bar.lines.count))
        .modifier(BrowserLayoutTitleLine(isOn: bar.region.edge == .top, band: BrowserLayoutPlan.titleBarHeight))
        .padding(.horizontal, BrowserLayoutGrid.inset)
        .padding(.vertical, BrowserLayoutPlan.barRowInset)
        .modifier(
            BrowserLayoutButtonRun(
                pieces: bar.lines.flatMap { BrowserLayoutPlan.pieces(in: .layoutRow($0)) }, context: context)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(bar.region.edge.seen.title))
    }

    /// The pieces that stand beside the rows, taking both.
    private func spanning(_ pieces: [LayoutPiece]) -> some View {
        ForEach(pieces) { piece in
            BrowserLayoutPieceView(piece: piece, form: .bar, context: context)
                .environment(\.browserLayoutSpansRows, true)
                .environment(\.browserLayoutBand, BrowserLayoutBand(depth: bar.height))
        }
    }
}

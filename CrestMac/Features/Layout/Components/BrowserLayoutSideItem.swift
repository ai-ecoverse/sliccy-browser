import SwiftUI

/// One item down a side: a piece as wide as the side, or a button row across
/// it, which in a rail stands its buttons one above the other.
struct BrowserLayoutSideItem: View {
    // MARK: - Variables

    let item: LayoutItem
    let side: BrowserLayoutPlan.Side
    /// Whether the item is the side's first row along the window's top,
    /// whose cells stand on the line of the window's buttons.
    let isTitleRow: Bool
    let context: BrowserLayoutPieceContext

    /// The room before a row's first piece: along the window's top, past
    /// what the top bar holds in the window's corner.
    private var leadingInset: CGFloat {
        isTitleRow && side.headStart > 0 ? side.headStart : BrowserLayoutGrid.inset
    }

    // MARK: - Actions - Presentation

    var body: some View {
        content
            // A rail's buttons stand under one another, so the whole rail is
            // one run.
            .modifier(
                BrowserLayoutButtonRun(pieces: side.isRail ? nil : BrowserLayoutPlan.pieces(in: item), context: context)
            )
    }

    @ViewBuilder private var content: some View {
        if let row = BrowserLayoutPlan.row(item) {
            rowView(row)
        } else if let piece = BrowserLayoutPlan.piece(item) {
            // The piece stands as tall as its component sizes it.
            BrowserLayoutPieceView(piece: piece, form: side.isRail ? .rail : .column, context: context)
                .padding(.horizontal, side.isRail ? 0 : BrowserLayoutPlan.sideInset)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func rowView(_ row: LayoutRow) -> some View {
        if side.isRail {
            VStack(spacing: BrowserLayoutPlan.gutter) {
                ForEach(BrowserLayoutPlan.pieces(in: .layoutRow(row))) { piece in
                    BrowserLayoutPieceView(piece: piece, form: .rail, context: context)
                }
            }
            .frame(maxWidth: .infinity)
            .environment(
                \.browserLayoutBand,
                BrowserLayoutBand(depth: min(CGFloat(side.region.extent), CGFloat(LayoutEdge.railMaximumWidth))))
        } else {
            BrowserLayoutRow(row: row, form: .row, context: context)
                .frame(height: BrowserLayoutPlan.fieldHeight)
                // Along the window's top, on the line of its buttons.
                .modifier(BrowserLayoutTitleLine(isOn: isTitleRow, band: BrowserLayoutPlan.rowHeight))
                .padding(.leading, leadingInset)
                .padding(.trailing, BrowserLayoutGrid.inset)
                .frame(height: BrowserLayoutPlan.rowHeight)
                .environment(\.browserLayoutBand, BrowserLayoutBand(depth: BrowserLayoutPlan.rowHeight))
                // The room round the row moves the window as the row does.
                .background { BrowserLayoutChromeSurface(isInEditor: context.isInEditor) }
        }
    }
}

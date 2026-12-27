import SwiftUI

/// A corner of its own: its pieces in a row, level with its bar's row
/// nearest the window's edge.
struct BrowserLayoutCornerView: View {
    // MARK: - Variables

    let corner: LayoutCornerRegion
    let bar: BrowserLayoutPlan.Bar
    let context: BrowserLayoutPieceContext

    // MARK: - Actions - Presentation

    var body: some View {
        let isTop = corner.corner.bar == .top
        let row = BrowserLayoutPlan.row(of: corner)
        BrowserLayoutRow(row: row, form: .bar, context: context)
            .frame(height: BrowserLayoutPlan.fieldHeight)
            .environment(\.browserLayoutBand, .row(of: 1))
            .modifier(BrowserLayoutTitleLine(isOn: isTop, band: BrowserLayoutPlan.titleBarHeight))
            .padding(.horizontal, BrowserLayoutGrid.inset)
            .padding(.vertical, BrowserLayoutPlan.barRowInset)
            .modifier(
                BrowserLayoutButtonRun(pieces: BrowserLayoutPlan.pieces(in: .layoutRow(row)), context: context)
            )
            .frame(maxHeight: .infinity, alignment: isTop ? .top : .bottom)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(corner.owner.title))
    }
}

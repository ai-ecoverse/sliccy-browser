import SwiftUI

/// The pieces the window's corner holds at a bar's start, level with its
/// first row, which stand there whether or not the sidebar they come from
/// shows.
struct BrowserLayoutBarLead: View {
    // MARK: - Variables

    let bar: BrowserLayoutPlan.Bar
    let context: BrowserLayoutPieceContext

    @Environment(\.browserLayoutGrid) private var grid

    // MARK: - Actions - Presentation

    var body: some View {
        HStack(spacing: grid.gap) {
            ForEach(bar.lead) { piece in
                BrowserLayoutPieceView(piece: piece, form: .bar, context: context)
            }
        }
        .environment(\.browserLayoutBand, .row(of: bar.lines.count))
        .frame(height: BrowserLayoutPlan.fieldHeight)
        .modifier(BrowserLayoutTitleLine(isOn: bar.region.edge == .top, band: BrowserLayoutPlan.titleBarHeight))
        .padding(.leading, BrowserLayoutGrid.inset)
        .padding(.trailing, grid.gap)
        .padding(.vertical, BrowserLayoutPlan.barRowInset)
        .frame(height: BrowserLayoutPlan.barHeight(rows: 1))
        .modifier(BrowserLayoutButtonRun(pieces: bar.lead, context: context))
        // The room round the pieces moves the window as the bar's does.
        .background { BrowserWindowTitleBarSurface() }
    }
}

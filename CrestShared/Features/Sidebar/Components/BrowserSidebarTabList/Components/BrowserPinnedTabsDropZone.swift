import SwiftUI

/// Where a Space with no pins takes a carried tab to pin it: a place that
/// grows in where the pins would stand while a tab is carried, and says what
/// dropping it there does. A line across stands it three cells long, and a
/// rail one cell with a pin in it.
struct BrowserPinnedTabsDropZone: View {
    // MARK: - Variables

    /// How tall a pin of the sidebar's grid stands.
    let tileHeight: CGFloat

    @Environment(\.browserPinnedTabArrangement) private var arrangement

    // MARK: - Actions - Presentation

    var body: some View {
        let run = arrangement.run
        label(run)
            .font(CrestTypography.label)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, run == nil ? CrestSpacing.medium : CrestSpacing.small)
            .frame(width: width(run), height: run?.tile.height ?? tileHeight)
            .frame(maxWidth: run == nil ? .infinity : nil)
            .background {
                BrowserPinnedTabPlace(
                    cornerRadius: run?.cornerRadius ?? BrowserSidebarMetrics.layerCornerRadius(), isOpen: true)
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder private func label(_ run: BrowserPinnedTabArrangement.Run?) -> some View {
        if let run, !run.isAcross {
            Image(systemName: "pin")
        } else if run != nil {
            Text("Drop here to pin", comment: "Where a tab dropped on a bar's empty pinned tabs is pinned.")
        } else {
            Text("Drop a tab here to pin it", comment: "Where a tab dropped on the empty pinned tabs is pinned.")
        }
    }

    private func width(_ run: BrowserPinnedTabArrangement.Run?) -> CGFloat? {
        guard let run else { return nil }
        return run.isAcross ? run.length(of: BrowserPinnedTabArrangement.dropZoneCells) : run.tile.width
    }
}

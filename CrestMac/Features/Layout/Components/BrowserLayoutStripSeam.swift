import SwiftUI

/// The hairline between two resting tabs of a strip. It goes beside a plate:
/// the shown tab's, or that of the chip under the pointer.
struct BrowserLayoutStripSeam: View {
    // MARK: - Static Variables

    private static let height: CGFloat = 14

    // MARK: - Variables

    let hover: BrowserLayoutStripHover
    /// The tabs either side of it.
    let tabs: [SidebarRow]
    let space: SpaceModel
    let model: BrowserRootModel

    // MARK: - Actions - Presentation

    var body: some View {
        let isBesidePlate = tabs.contains { tab in
            tab.id == hover.chipID || BrowserLayoutTabChip.shows(tab, in: space, of: model)
        }
        Rectangle()
            .fill(CrestColor.subtleBorder)
            .frame(width: CrestLayout.hairline, height: Self.height)
            .opacity(isBesidePlate ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

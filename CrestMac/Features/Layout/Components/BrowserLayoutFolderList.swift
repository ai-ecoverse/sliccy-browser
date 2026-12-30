import SwiftUI

/// A folder's tabs, in the popover its chip opens.
struct BrowserLayoutFolderList: View {
    // MARK: - Static Variables

    private static let rowWidth: CGFloat = 240
    /// How tall the list gets before it scrolls.
    private static let tallest: CGFloat = 420

    // MARK: - Variables

    let model: BrowserRootModel
    let space: SpaceModel
    let folderID: UUID
    let dismiss: () -> Void

    // MARK: - Actions - Presentation

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(space.sidebar.inside(folderID).rows) { row in
                    if row.kind == .split {
                        BrowserLayoutSplitChip(
                            model: model, space: space, row: row, isRail: false, didChoose: dismiss
                        )
                        .frame(width: Self.rowWidth)
                    } else {
                        BrowserLayoutTabChip(model: model, space: space, row: row, isRail: false, didChoose: dismiss)
                            .frame(width: Self.rowWidth)
                    }
                }
            }
            .padding(CrestSpacing.small)
        }
        .frame(maxHeight: Self.tallest)
        .fixedSize(horizontal: true, vertical: false)
        // The popover's chips stand apart from the strip's carry.
        .environment(\.browserLayoutStripHolder, nil)
    }
}

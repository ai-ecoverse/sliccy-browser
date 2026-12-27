import SwiftUI

/// A piece as its name and its symbol: in a person's hand, and in place of one
/// that has nothing to show while its window is being arranged, such as Now
/// Playing with nothing playing.
struct MobileLayoutStandIn: View {
    // MARK: - Variables

    let piece: LayoutPiece

    // MARK: - Actions - Drawing

    var body: some View {
        let summary = MobileLayoutPieceSummary(piece)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: CrestSpacing.small) {
                Image(systemName: summary.symbol)
                Text(summary.title).lineLimit(1)
            }
            .padding(.horizontal, CrestSpacing.medium)
            Image(systemName: summary.symbol)
        }
        .font(CrestTypography.controlTitle)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, minHeight: CrestLayout.minimumHitTarget, maxHeight: .infinity)
    }
}

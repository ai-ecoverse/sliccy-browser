import SwiftUI

/// A split's tabs side by side in one row, each an equal section, the first
/// wider by the indent its favicon moves in past the folders around the
/// split, so every tab keeps the same room for its title.
struct BrowserSidebarSplitGroupSections: Layout {
    // MARK: - Variables

    /// How far the first tab moves its favicon in.
    let leadingIndent: CGFloat

    // MARK: - Actions - Layout

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width =
            proposal.width
            ?? subviews.reduce(leadingIndent) { $0 + $1.sizeThatFits(.unspecified).width }
        let height =
            zip(subviews, widths(across: width, count: subviews.count))
            .map { $0.sizeThatFits(ProposedViewSize(width: $1, height: proposal.height)).height }
            .max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(across: bounds.width, count: subviews.count)) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }

    /// Each section's width across `width`, for `count` tabs.
    private func widths(across width: CGFloat, count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        let share = max(width - leadingIndent, 0) / CGFloat(count)
        return (0..<count).map { $0 == 0 ? share + leadingIndent : share }
    }
}

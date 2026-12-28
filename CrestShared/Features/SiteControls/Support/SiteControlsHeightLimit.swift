import SwiftUI

/// Lays out its one view as tall as that view would be, up to `maxHeight` and
/// the height it is offered, and offers it that height: a scroll view in it
/// fits its content, and scrolls only past the limit.
struct SiteControlsHeightLimit: Layout {
    // MARK: - Variables

    let maxHeight: CGFloat

    // MARK: - Actions - Layout

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let natural = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: natural.width, height: min(natural.height, maxHeight, proposal.height ?? .infinity))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

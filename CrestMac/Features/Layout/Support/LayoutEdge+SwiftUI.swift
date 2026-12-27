import SwiftUI

/// An edge of the layout as SwiftUI lays it out, all of it following which
/// way the core says the window's middle lies from the edge.
extension LayoutEdge {
    // MARK: - Variables

    /// The window's edge the region stands along.
    var edge: Edge {
        if inward.x != 0 { return inward.x > 0 ? .leading : .trailing }
        return inward.y > 0 ? .top : .bottom
    }

    /// Against the window's edge.
    var alignment: Alignment {
        switch edge {
        case .leading: .leading
        case .trailing: .trailing
        case .top: .top
        case .bottom: .bottom
        }
    }

    /// Against the region's inner edge, which faces the page.
    var innerAlignment: Alignment {
        switch edge {
        case .leading: .trailing
        case .trailing: .leading
        case .top: .bottom
        case .bottom: .top
        }
    }

    // MARK: - Actions - Measuring

    /// `distance` toward the page from the edge, as an offset.
    func inward(_ distance: CGFloat) -> CGSize {
        CGSize(width: CGFloat(inward.x) * distance, height: CGFloat(inward.y) * distance)
    }

    /// How far `translation` reaches toward the page from the edge.
    func reach(of translation: CGSize) -> CGFloat {
        CGFloat(inward.x) * translation.width + CGFloat(inward.y) * translation.height
    }
}

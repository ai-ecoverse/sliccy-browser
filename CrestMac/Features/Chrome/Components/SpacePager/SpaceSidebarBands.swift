import SwiftUI

extension EnvironmentValues {
    @Entry var spaceSidebarBands: SpaceSidebarBands?
}

/// Where the parts of each Space's sidebar page lie, as the pages lay out,
/// and how far the Spaces of one group show each alike: the same pinned
/// extensions, and the same pinned tabs while the group shares them. The
/// pager holds the parts at the top of its pages that two Spaces show alike
/// still while it slides between them, and asks for them as a slide begins.
@MainActor
final class SpaceSidebarBands {
    // MARK: - Types

    /// How far the Spaces of a group show a part of their pages alike, the
    /// least first.
    enum Sharing: Comparable {
        /// Each Space shows its own.
        case none
        /// The Spaces that share their pinned tabs show the same.
        case pins
        /// Every Space of the group shows the same.
        case group
    }

    /// What a part of a page is.
    enum PartID: Hashable {
        case pinnedTabs
        /// The Space's title, over its tabs.
        case title
        case tabs
        /// An item the layout stands in the page by itself.
        case item(UUID)
    }

    /// A part of a page, from its top to its bottom, and how far a group
    /// shares it.
    private struct Part {
        let reach: ClosedRange<CGFloat>
        let sharing: Sharing
    }

    // MARK: - Static Variables

    /// The coordinate space of a Space's sidebar page, from the top of the
    /// view the pager hosts it in.
    static let page = "space-sidebar-page"
    /// How far apart two places still count as the same.
    private static let tolerance: CGFloat = 0.5

    // MARK: - Variables

    /// Each Space's page, by its parts.
    private var pages: [UUID: [PartID: Part]] = [:]

    // MARK: - Actions - Bands

    /// How much of the top of their pages `first` and `second` show alike:
    /// down to the first part that differs between them. Nothing for Spaces
    /// of two groups, or when that holds nothing above the room a selected
    /// pin's glow takes.
    func sharedHeight(between first: SpaceModel, and second: SpaceModel) -> CGFloat {
        guard first.profileID == second.profileID, let page = pages[first.id], let other = pages[second.id]
        else { return 0 }
        let shared = first.pinSource.id == second.pinSource.id ? Sharing.pins : .group
        var height = min(
            Self.sharedHeight(of: page, with: other, shared: shared),
            Self.sharedHeight(of: other, with: page, shared: shared))
        // A part beside the one that differs moves whole, never cut in two.
        let reaches = page.values.map(\.reach) + other.values.map(\.reach)
        while let cut = reaches.first(where: {
            $0.lowerBound < height - Self.tolerance && $0.upperBound > height + Self.tolerance
        }) {
            height = cut.lowerBound
        }
        return height > BrowserTabSelectionGlow.outset + Self.tolerance ? height : 0
    }

    /// How far down `page` the parts that `other` shows alike reach, given
    /// parts `shared` at least that far.
    private static func sharedHeight(of page: [PartID: Part], with other: [PartID: Part], shared: Sharing) -> CGFloat {
        let differing = page.filter { id, part in
            guard part.sharing >= shared, let match = other[id]?.reach else { return true }
            return abs(match.lowerBound - part.reach.lowerBound) >= tolerance
                || abs(match.upperBound - part.reach.upperBound) >= tolerance
        }
        return differing.values.map(\.reach.lowerBound).min() ?? page.values.map(\.reach.upperBound).max() ?? 0
    }

    // MARK: - Mutators

    /// Records where the part `id` of `spaceID`'s page lies in it, `frame`,
    /// which a group shares as far as `sharing`.
    func record(_ frame: CGRect, of id: PartID, sharing: Sharing, for spaceID: UUID) {
        pages[spaceID, default: [:]][id] = Part(reach: frame.minY...frame.maxY, sharing: sharing)
    }

    /// Forgets the part `id` of `spaceID`'s page, which no longer shows it.
    func forget(_ id: PartID, for spaceID: UUID) {
        pages[spaceID]?[id] = nil
    }
}

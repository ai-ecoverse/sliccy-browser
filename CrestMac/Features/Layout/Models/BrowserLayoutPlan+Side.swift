import SwiftUI

extension BrowserLayoutPlan {
    /// One side of the window, in the order it draws: what stands above the
    /// Space's own pieces, the Space's own pieces with whatever stands among
    /// them, which page with the Space, and what stands below them.
    struct Side {
        private(set) var region: LayoutRegion
        let edge: HorizontalEdge
        /// What stands above the Space's own pieces.
        private(set) var head: [LayoutItem] = []
        /// The Space's own pieces and what stands among them, in order, from
        /// the first of them to the last.
        private(set) var spaceItems: [LayoutItem] = []
        /// The pieces that belong to the shown Space, in order: its pinned
        /// extensions, its pinned tabs and its open tabs, which its title
        /// heads.
        private(set) var spacePieces: [LayoutPiece] = []
        /// What stands below the Space's own pieces.
        private(set) var foot: [LayoutItem] = []

        /// Whether the side was given less room than its rows need, so it
        /// draws as a rail whatever width it keeps.
        private(set) var isNarrowed = false
        /// How the core stands the side, where it has placed the window.
        private var placement: LayoutEdgePlacement?

        /// Whether the side hides for now, with the sidebar or for the page
        /// only, and whether it hides until the pointer reaches its edge.
        var isConcealed: Bool { placement?.isConcealed ?? false }
        var hides: Bool { placement?.hides ?? false }
        /// The pieces the side gives a top bar whenever it hides.
        var lends: [LayoutPiece] { placement?.lends ?? [] }
        /// How far in from the window's edge the side's first row starts,
        /// wherever the side reaches the window's top: past what the top bar
        /// holds in the window's corner. Nothing where it holds none there.
        var headStart: CGFloat { CGFloat(placement?.headStartInset ?? 0) }
        /// How wide the side stands before it gives way to the page, where the
        /// core has placed the window.
        var placedWidth: CGFloat? { placement.map { CGFloat($0.depth) } }

        /// Whether the side draws as a narrow rail of icons.
        var isRail: Bool {
            isNarrowed || region.extent <= Double(LayoutEdge.railMaximumWidth)
        }

        /// The side drawn as a rail, for room too narrow for its rows.
        var narrowed: Side {
            var side = self
            side.isNarrowed = true
            return side
        }

        /// Whether the side starts with a row of buttons across it.
        @MainActor var startsWithRow: Bool {
            region.items.first.flatMap(BrowserLayoutPlan.row) != nil
        }

        /// Whether the side starts with the window's buttons.
        @MainActor var holdsWindowButtons: Bool {
            BrowserLayoutPlan.startsWithWindowButtons(region.items)
        }

        /// Whether the side, holding the Space pager, mounts it: wide, with
        /// pieces of the Space's own to page. Library and Downloads open in it.
        var mountsPager: Bool {
            !isRail && !spacePieces.isEmpty
        }

        /// Whether the side holds the Space's open tabs.
        var holdsOpenTabs: Bool {
            spacePieces.contains { $0.kind == .openTabs }
        }

        /// The side `region` stands, each of its items on a line of its own.
        @MainActor init(region: LayoutRegion) {
            self.region = region
            edge = region.edge == .trailing ? .trailing : .leading
            split(by: nil)
        }

        /// Stands the side as the core places it, without the pieces it gives
        /// a top bar.
        @MainActor mutating func place(as placement: LayoutEdgePlacement) {
            let parts = placement.parts
            self.placement = placement
            region.items = parts.head + parts.body + parts.foot
            stand(head: parts.head, spaceItems: parts.body, foot: parts.foot)
        }

        /// Stands the side's items in the parts it draws them in.
        @MainActor mutating func stand(head: [LayoutItem], spaceItems: [LayoutItem], foot: [LayoutItem]) {
            self.head = head
            self.spaceItems = spaceItems
            self.foot = foot
            spacePieces = spaceItems.compactMap(BrowserLayoutPlan.spacePiece)
        }
    }
}

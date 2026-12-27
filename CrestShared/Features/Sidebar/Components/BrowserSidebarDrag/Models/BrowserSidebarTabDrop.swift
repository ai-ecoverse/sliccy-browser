import CoreGraphics
import Foundation

/// What letting go over the middle of a saved or open tab's row makes, part
/// by part across the row: on its left a split with the carried tab first, in
/// its middle a folder of the two, on its right a split with the carried tab
/// last, made in the tab's own section. A split's tabs offer only their two
/// sides, since no folder goes in a split, and a split shown as one row, or a
/// split's chip across a bar, offers its two ends. A row too short across for
/// its parts floats them out of it instead, in one cluster toward the
/// window's middle, and a card opens them within its edges, the folder over
/// the two splits. Which parts stand, where they float, and which is lit, is
/// the core's to say, from the drop targets it listed as the lift began.
enum BrowserSidebarTabDrop {
    // MARK: - Types

    /// One part of the row, and what letting go over it makes.
    struct Part: Hashable, Sendable {
        /// The tab the lift makes a split or a folder with.
        let tabID: UUID
        /// Whether the part makes a folder rather than a split.
        let makesFolder: Bool
        /// The member the lift becomes in the split, or nil after the others.
        let index: Int?
        /// How many tabs the split holds once the lift joins it.
        let slots: Int
        /// Where the lift stands among those tabs.
        let carriedSlot: Int
        /// What letting go over the part makes, as the part and the bubble
        /// under the carried tab name it.
        let label: SidebarChromeLabel
    }

    /// Where the parts of a row too short across for them float out of it,
    /// in the window's points.
    struct Floating: Equatable, Sendable {
        /// Where the cluster stands.
        let frame: CGRect
        /// Where each part stands in it, in the row's order.
        let parts: [CGRect]
        /// Where the row they come out of stands.
        let row: CGRect

        /// The point of the cluster nearest the middle of its row, which it
        /// grows out of and goes back into.
        var origin: CGPoint {
            CGPoint(
                x: min(max(row.midX, frame.minX), frame.maxX), y: min(max(row.midY, frame.minY), frame.maxY))
        }

        /// Whether the lit part's name stands over the cluster rather than
        /// under it: where the cluster floats up out of a row below it, so
        /// the name is never between the two.
        var namesAbove: Bool {
            row.midY > frame.maxY
        }
    }

    /// Where the parts of a card stand on it, in the window's points.
    struct OnCard: Equatable, Sendable {
        /// Where the card stands.
        let card: CGRect
        /// Where each part stands within the card's edges, in the card's order.
        let parts: [CGRect]
    }

    /// The row's parts as the lift over it lights them.
    struct Highlight: Equatable, Sendable {
        let rowID: BrowserSidebarReorderItemID
        let parts: [Part]
        /// The part the pointer is over, or level with.
        let lit: Int
        /// Where the parts float out of the row, or nil while they lie
        /// across it.
        let floating: Floating?
        /// Where the parts stand on the row's card, or nil for a row, which
        /// they share evenly across.
        let onCard: OnCard?

        /// What letting go where the pointer is makes.
        var litPart: Part {
            parts[lit]
        }
    }
}

extension BrowserSidebarTabDrop.Part {
    // MARK: - Initializers

    /// The part the core offers as `part`.
    init(_ part: CarryTabPart) {
        self.init(
            tabID: part.tabID, makesFolder: part.makesFolder, index: part.index, slots: part.slots,
            carriedSlot: part.carriedSlot, label: part.label)
    }
}

extension BrowserSidebarTabDrop.Highlight {
    // MARK: - Initializers

    /// The parts of the row a carry aims at as `drop`, lit where the core
    /// says the pointer is, floating where it floats them.
    init(_ drop: CarryOnTab) {
        self.init(
            rowID: BrowserSidebarReorderItemID(drop.row), parts: drop.parts.map(BrowserSidebarTabDrop.Part.init),
            lit: drop.lit, floating: drop.floating.map(BrowserSidebarTabDrop.Floating.init),
            onCard: drop.onCard.map(BrowserSidebarTabDrop.OnCard.init))
    }
}

extension BrowserSidebarTabDrop.Floating {
    // MARK: - Initializers

    /// The cluster the core floats out of a row as `floating`.
    init(_ floating: CarryFloatingParts) {
        self.init(frame: floating.frame.rect, parts: floating.parts.map(\.rect), row: floating.row.rect)
    }
}

extension BrowserSidebarTabDrop.OnCard {
    // MARK: - Initializers

    /// The parts the core opens on a card as `parts`.
    init(_ parts: CarryCardParts) {
        self.init(card: parts.card.rect, parts: parts.parts.map(\.rect))
    }
}

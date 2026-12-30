//
//  BrowserLayoutColumnFit.swift
//  CrestMac
//

import SwiftUI

/// Stands the blocks down a side one above the other, as the core shares
/// its height between them: each as tall as it would be, those that grow
/// sharing what is left, and, where the side runs short, what grows giving
/// way first, then the tallest, each no shorter than the least it draws at.
/// With nothing growing, what is left stands before the side's foot.
struct BrowserLayoutColumnFit: Layout {
    // MARK: - Types

    /// Marks the blocks of the side's foot, which stand at its bottom.
    struct StandsInFoot: LayoutValueKey {
        static let defaultValue = false
    }

    /// A growing block's share of what the side has left beside the other
    /// blocks that grow.
    struct Weight: LayoutValueKey {
        static let defaultValue = 1
    }

    /// The blocks as last measured, at the width they were measured at.
    struct Cache {
        var width: CGFloat?
        var blocks: [LayoutBlockMeasure] = []
    }

    // MARK: - Static Variables

    /// Taller than any window: a block this tall given all the room there
    /// is grows into the side's room.
    private static let unbounded: CGFloat = 50_000

    // MARK: - Variables

    let core: CrestCore

    // MARK: - Initializers

    func makeCache(subviews: Subviews) -> Cache {
        Cache()
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = Cache()
    }

    // MARK: - Actions - Layout

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width =
            proposal.width
            ?? subviews.map { $0.sizeThatFits(ProposedViewSize(width: nil, height: nil)).width }.max() ?? 0
        let blocks = blocks(of: subviews, width: width, cache: &cache)
        // The side fills the height it is given, its foot at its bottom.
        let height =
            proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? CGFloat(blocks.map(\.height).reduce(0, +))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let blocks = blocks(of: subviews, width: bounds.width, cache: &cache)
        let share = try? core.query(PlaceColumn(blocks: blocks, room: Double(bounds.height)))
        let foot = subviews.firstIndex { $0[StandsInFoot.self] }
        var y = bounds.minY
        for index in subviews.indices {
            if index == foot { y += CGFloat(share?.leftover ?? 0) }
            let height = CGFloat(share?.heights[index] ?? blocks[index].height)
            subviews[index].place(
                at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height
        }
    }

    // MARK: - Actions - Measuring

    /// Each block as tall as it would be, the least it draws at and whether
    /// it grows, at `width`.
    private func blocks(of subviews: Subviews, width: CGFloat, cache: inout Cache)
        -> [LayoutBlockMeasure]
    {
        if cache.width == width, cache.blocks.count == subviews.count { return cache.blocks }
        cache.width = width
        cache.blocks = subviews.map { subview in
            let least = subview.sizeThatFits(ProposedViewSize(width: width, height: 0)).height
            let height = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            let most = subview.sizeThatFits(ProposedViewSize(width: width, height: .infinity)).height
            return LayoutBlockMeasure(
                height: Double(max(least, height)), least: Double(least), grows: most >= Self.unbounded,
                weight: subview[Weight.self])
        }
        return cache.blocks
    }
}

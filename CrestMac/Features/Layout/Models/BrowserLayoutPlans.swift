import SwiftUI

/// The plans a window last drew from, kept until what they come from
/// changes, so everything that reads the window's layout as it draws shares
/// one, and a resize asks the core once a frame.
@MainActor
final class BrowserLayoutPlans {
    // MARK: - Types

    /// What a measured plan comes from: the layout, and how far the person's
    /// columns stand apart.
    private struct Source: Equatable {
        let layout: DeviceLayout?
        let gap: CGFloat
    }

    // MARK: - Variables

    private var measured: (source: Source, plan: BrowserLayoutPlan)?
    private var placed: (source: Source, facts: WindowFacts?, plan: BrowserLayoutPlan)?

    // MARK: - Actions - Planning

    /// The plan for `layout`, measured by `core`.
    func measured(_ layout: DeviceLayout?, by core: CrestCore) -> BrowserLayoutPlan {
        let source = Source(layout: layout, gap: BrowserLayoutGrid.spacedGap)
        if let measured, measured.source == source { return measured.plan }
        let plan = BrowserLayoutPlan(layout).measured(by: core)
        measured = (source, plan)
        return plan
    }

    /// The plan for `layout` as `core` places it in the window `facts`
    /// describe, or measured alone before the window has a size.
    func placed(_ layout: DeviceLayout?, in facts: WindowFacts?, by core: CrestCore) -> BrowserLayoutPlan {
        let source = Source(layout: layout, gap: BrowserLayoutGrid.spacedGap)
        if let placed, placed.source == source, placed.facts == facts { return placed.plan }
        let placement = layout.flatMap { layout in
            facts.flatMap { try? core.query(PlaceWindow(layout: layout, facts: $0)) }
        }
        let plan = measured(layout, by: core).placed(placement)
        placed = (source, facts, plan)
        return plan
    }
}

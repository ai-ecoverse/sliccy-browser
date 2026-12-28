import AppKit
import SwiftUI

// MARK: - Sidebar Floor

extension BrowserRootModel {
    /// The narrowest any sidebar draws, as the core measures it.
    @MainActor static var leastSidebarWidth: CGFloat {
        CGFloat((try? CrestCore.answer(MeasureLeastSidebar(gap: Double(BrowserLayoutGrid.spacedGap)))) ?? 0)
    }

    /// The narrowest a person drags the sidebar: as narrow as keeps every
    /// piece of its widest row of buttons on its columns. Nil where the
    /// sidebar keeps the width its layout gives it.
    var sidebarFloor: CGFloat? {
        let plan = layoutPlan
        guard let primary = plan.primary, !primary.isRail else { return nil }
        return plan.dragFloor(of: primary)
    }

    /// Says the sidebar met its floor: it shakes, and the trackpad taps.
    func sidebarHitFloor() {
        sidebarFloorHits += 1
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}

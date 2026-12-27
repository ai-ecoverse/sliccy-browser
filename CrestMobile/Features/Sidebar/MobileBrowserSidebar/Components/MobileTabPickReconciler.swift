import SwiftUI

/// Keeps what the window has picked to the rows the list still has, while the
/// list picks: a tab that closed, or a split that changed, is let go of, and a
/// tab that came into a picked folder is picked with it. It draws nothing and
/// observes the list by itself, so the page around it is not rebuilt with every
/// row.
struct MobileTabPickReconciler: View {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    let reorderState: BrowserSidebarReorderState

    /// The rows as a pick takes them, or nil while nothing is picked or while a
    /// drag has them in hand.
    private var units: [[BrowserSelectionItemID]]? {
        guard context.isPicking, !reorderState.hasLiftInFlight else { return nil }
        return BrowserSidebarSelection.itemUnits(in: context.browser)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: units) { _, units in
                guard let units else { return }
                BrowserSidebarPicks.reconcile(units: units, in: context)
            }
    }
}

import SwiftUI

/// The Space's current tabs as one drop section, on every shell: the new-tab row
/// and the run of rows below it, or of cards where the person chose a look that
/// stands open tabs as cards.
///
/// The current tabs are a run of their own inside this section's zone. They
/// start below the new-tab row, which is where a cleared list has to show that
/// it will still take a drop.
struct BrowserCurrentTabsDropSection: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let context: BrowserSidebarListContext
    let openNewTab: () -> Void

    @Environment(\.browserOpenTabsCards) private var cards

    private var section: BrowserSidebarReorderSection {
        .tabs(placement: .current, folderID: nil)
    }

    var body: some View {
        let list = context.space.sidebar.section(.current)
        VStack(spacing: 0) {
            BrowserNewTabRow(capabilities: context.capabilities, action: openNewTab)

            if let cards {
                BrowserOpenTabCards(list: list, context: context, cards: cards)
                    .equatable()
                    .transition(.identity)
                // One line of cards keeps its own room under it, where a
                // sideways drag still moves the cards.
                if !cards.movesSideways { endDropTarget }
            } else if context.capabilities.reservesReorderSectionZones {
                BrowserSidebarListRows(list: list, context: context)
                    .equatable()
                    // Another look takes the rows' place in one step, so no
                    // tab stands in the list twice while it does.
                    .transition(.identity)
                endDropTarget
            } else {
                BrowserSidebarListRows(list: list, context: context) { items in
                    // A cleared list has no row to draw the seam on, so it
                    // keeps a band under the new-tab row for the line to stand
                    // in.
                    if items.isEmpty {
                        Color.clear
                            .frame(height: metrics.sectionEndBandHeight)
                            .contentShape(.rect)
                            .accessibilityHidden(true)
                    }
                }
                .equatable()
                .browserSidebarReorderSectionIndicator(
                    section,
                    state: sidebarInteraction.sidebarReorderState
                )
            }
        }
        .contentShape(.rect)
        .browserSidebarReorderZone(
            .section(section),
            state: sidebarInteraction.sidebarReorderState,
            // A grid or a line of cards is a zone of its own, just as large as
            // its cards.
            isActive: cards?.carryTiles == nil,
            arrangement: cards?.carry
        )
        .modifier(
            BrowserSidebarSectionReservation(
                section: section,
                state: sidebarInteraction.sidebarReorderState,
                capabilities: context.capabilities
            )
        )
        .accessibilityHint("Drop a tab here to make it a current tab")
    }

    /// Where the open tabs end. Also the band a cleared list draws its
    /// insertion line in: it sits directly below the new-tab row then, where
    /// the first current tab would appear.
    private var endDropTarget: some View {
        BrowserCurrentTabsEndDropTarget(context: context)
            .browserSidebarReorderSectionIndicator(
                section,
                state: sidebarInteraction.sidebarReorderState
            )
    }

    private var metrics: BrowserSidebarTabListMetrics {
        context.capabilities.tabListMetrics
    }
}

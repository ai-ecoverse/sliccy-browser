import SwiftUI

/// The menu a one-row split's chevron holds. Where a finger holds the chevron,
/// the whole split shows above the menu, as the menu acts on all of it: the
/// chevron alone stands so close to the screen's edge that the system would
/// move it in, over the first tab's favicon. Anywhere else it is the menu
/// alone.
struct BrowserSidebarSplitGroupMenu: ViewModifier {
    // MARK: - Static Variables

    /// How wide the split above its menu is, as wide as a held tab's card.
    private static let previewWidth: CGFloat = 320

    // MARK: - Variables

    let configuration: BrowserSidebarSplitGroupRowConfiguration
    let interaction: BrowserSidebarSplitGroupRowInteractionContext

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        if configuration.capabilities.supportsTouch, configuration.capabilities.supportsOrganization {
            content.contextMenu {
                menuItems
            } preview: {
                BrowserSplitGroupDragPreview(
                    members: configuration.members,
                    favicons: configuration.context.favicons,
                    profileID: configuration.dragItem.profileID,
                    rowWidth: Self.previewWidth,
                    sourceHeight: configuration.capabilities.minimumHitTarget
                        + BrowserSidebarMetrics.containerPadding * 2,
                    showsOneRow: true
                )
            }
        } else {
            content.contextMenu {
                if configuration.capabilities.supportsOrganization { menuItems }
            }
        }
    }

    private var menuItems: some View {
        BrowserSidebarMenu(splitOf: configuration, interaction: interaction)
            .onAppear {
                configuration.sidebarInteraction.sidebarReorderState.yieldToCompetingInteraction()
            }
    }
}

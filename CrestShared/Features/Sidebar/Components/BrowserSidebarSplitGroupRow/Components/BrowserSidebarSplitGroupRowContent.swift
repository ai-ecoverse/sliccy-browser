import SwiftUI

/// The split as the sidebar shows it: one row of its tabs side by side until
/// the person opens it, and then its tab rows under the group's header, their
/// icons and titles one folder step past the header's as a folder's tabs are.
/// Each member can be dragged out. A split being renamed shows its header for
/// the name, whichever it shows. While the sidebar picks, one circle at its end
/// stands for all of its tabs.
struct BrowserSidebarSplitGroupRowContent: View {
    let configuration: BrowserSidebarSplitGroupRowConfiguration
    let interaction: BrowserSidebarSplitGroupRowInteractionContext

    @Environment(\.sidebarLayerDepth) private var depth
    @Environment(\.sidebarRowContentIndent) private var folderIndent

    var body: some View {
        Group {
            if configuration.isCompact, !interaction.isRenaming {
                HStack(spacing: 0) {
                    BrowserSidebarSplitGroupLine(configuration: configuration, interaction: interaction)
                    if configuration.context.isPicking { BrowserSplitPickButton(configuration: configuration) }
                }
            } else {
                list
            }
        }
        .environment(\.sidebarLayerDepth, depth + 1)
        // The folder surface around the split pads its top and bottom.
        .padding(.horizontal, BrowserSidebarMetrics.containerPadding)
    }

    /// The header with the split's tabs listed under it.
    private var list: some View {
        VStack(spacing: configuration.metrics.memberSpacing) {
            BrowserSidebarSplitGroupHeader(
                configuration: configuration,
                interaction: interaction
            )

            // Each member keeps its own identity: selecting one prepositions
            // the sidebar's scroll onto the row the page will zoom from, and a
            // group whose rows shared one identity would scroll to the wrong
            // place — or to nowhere at all.
            ForEach(configuration.members, id: \.id) { member in
                BrowserSidebarTabRow(tab: member, context: configuration.context, isSplitGroupMember: true)
                    .equatable()
                    .id(BrowserSidebarReorderItemID.tab(member.id))
            }
            .environment(\.sidebarRowContentIndent, folderIndent + BrowserFolderLayout.contentIndent)
        }
    }
}

/// The circle that picks a whole split, whose first tab stands for it.
struct BrowserSplitPickButton: View {
    let configuration: BrowserSidebarSplitGroupRowConfiguration

    var body: some View {
        if let first = configuration.members.first {
            BrowserTabPickButton(item: .tab(first.id), context: configuration.context)
        }
    }
}

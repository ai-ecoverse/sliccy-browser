import SwiftUI

/// The folder's own row: the control a reader opens it with, wearing the
/// surface, the drag source, and the drop feedback that belong to the folder
/// rather than to its contents.
struct BrowserFolderHeader: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let configuration: BrowserFolderGroupConfiguration
    let interaction: BrowserFolderGroupInteractionContext

    /// The card the folder draws itself as, where its list stands its tabs as
    /// cards, in place of its row.
    @Environment(\.browserTabCard) private var card

    private var folder: FolderStateModel { configuration.folder }

    var body: some View {
        Group {
            if let card {
                BrowserFolderTabCard(configuration: configuration, interaction: interaction, card: card)
                    .modifier(BrowserFolderSelectionAccessibility(folderID: folder.id, browser: configuration.browser))
            } else {
                row
            }
        }
        .modifier(
            BrowserTabSelectionTarget(
                tabID: nil, browser: configuration.browser,
                assignment: configuration.folderRuntimeAssignment.spaceAssignment,
                isEnabled: configuration.isAvailableForDisplay
                    && interaction.editingFolderRequest.wrappedValue != configuration.folderRuntimeAssignment,
                folderID: folder.id)
        )
        .browserFolderDraggable(
            folder: folder,
            profileID: configuration.profileID,
            spaceID: configuration.spaceID,
            reorder: BrowserSidebarReorderContext(
                browser: configuration.browser,
                spaceAccess: configuration.spaceAccess,
                state: sidebarInteraction.sidebarReorderState
            ),
            isEnabled: interaction.editingFolderRequest.wrappedValue
                != configuration.folderRuntimeAssignment
                && configuration.isAvailableForDisplay,
            requiresSelectedSpace: true
        )
        .environment(\.browserDragCard, dragPicture)
        // The one thing a section's zone cannot say: that releasing *here* files
        // the lifted folder inside this one rather than beside it. The seam
        // above the header is already drawn by the row's own reorder indicator,
        // on every shell, so the header carries only the nesting answer.
        .overlay {
            // A card lights itself, in its own shape.
            if card == nil {
                BrowserFolderNestDropHighlight(
                    state: sidebarInteraction.sidebarReorderState, folderID: folder.id, depth: configuration.depth)
            }
        }
    }

    /// The whole card a drag carries, or nil for a row, whose drag draws the
    /// folder with its rows.
    private var dragPicture: BrowserDragCard? {
        guard let card = card?.whole else { return nil }
        return BrowserDragCard { [configuration, interaction] in
            BrowserFolderTabCard(configuration: configuration, interaction: interaction, card: card, isPicture: true)
                .frame(width: card.width)
        }
    }

    private var row: some View {
        BrowserFolderHeaderControl(
            configuration: configuration,
            interaction: interaction
        )
        .modifier(BrowserFolderSelectionAccessibility(folderID: folder.id, browser: configuration.browser))
        // Inside the folder's padding, as a Split View's header is inside its own.
        .padding(.horizontal, BrowserSidebarMetrics.layerInset + BrowserSidebarMetrics.containerPadding)
        // The separation a tab row keeps, so the two stand alike.
        .padding(
            .vertical,
            BrowserSidebarDensity.current.rowSeparation(
                hasBorders: BrowserDeviceAppearanceStore.shared.tabs.borders.bordersEveryTab) / 2
        )
    }
}

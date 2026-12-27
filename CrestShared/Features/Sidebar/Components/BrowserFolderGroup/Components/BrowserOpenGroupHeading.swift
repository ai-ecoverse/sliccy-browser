import SwiftUI

/// The name of a tab group that stands open over its list, in large bold type
/// in the Space's ink, and the group's menu at its end. A tap on the name
/// edits it in place, as the menu's Rename does.
struct BrowserOpenGroupHeading: View {
    // MARK: - Static Variables

    /// How small a long name may get before it is cut.
    private static let smallestScale = 0.7

    // MARK: - Variables

    let configuration: BrowserFolderGroupConfiguration
    let interaction: BrowserFolderGroupInteractionContext

    @Environment(\.openGroup) private var openGroup

    private var folder: FolderStateModel { configuration.folder }

    private var isRenaming: Bool {
        interaction.editingFolderRequest.wrappedValue == configuration.folderRuntimeAssignment
    }

    // MARK: - Actions - Presentation

    var body: some View {
        HStack(spacing: CrestSpacing.medium) {
            Group {
                if isRenaming { nameField } else { name }
            }
            .font(.title.bold())
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if configuration.capabilities.supportsOrganization { menu }
        }
        .frame(maxHeight: .infinity)
        .foregroundStyle(.primary)
        .overlay {
            if interaction.isChoosingColor.wrappedValue || interaction.isChoosingIcon.wrappedValue
                || interaction.isConfirmingDeletion.wrappedValue
            {
                BrowserDeferredFolderHeaderPresentations(
                    folder: folder, space: configuration.context.space, interaction: interaction)
            }
        }
        .onAppear(perform: interaction.beginTitleEditingIfNeeded)
        .onChange(of: interaction.editingFolderRequest.wrappedValue) { interaction.beginTitleEditingIfNeeded() }
        // The name typed so far is kept however the group closes.
        .onChange(of: openGroup?.isOpen) { _, isOpen in
            if isOpen != true { interaction.commitTitle() }
        }
        .onDisappear(perform: interaction.commitTitle)
    }

    private var name: some View {
        Button(action: interaction.beginRenaming) {
            Text(folder.shownTitle)
                .minimumScaleFactor(Self.smallestScale)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(folder.kind.spokenName(folder.shownTitle))
        .accessibilityHint(folder.kind.renameTitle)
        .accessibilityAddTraits(.isHeader)
    }

    private var nameField: some View {
        BrowserSidebarNameField(
            prompt: folder.kind.namePrompt, draft: interaction.draftTitle, commit: interaction.commitTitle,
            cancel: interaction.cancelTitleEditing)
    }

    private var menu: some View {
        Menu {
            BrowserSidebarMenu(folderOf: configuration, interaction: interaction)
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .frame(width: CrestSpacing.extraExtraLarge, height: CrestSpacing.extraExtraLarge)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .crestGlassButtonStyle()
        .buttonBorderShape(.circle)
        .tint(.primary)
        .disabled(!configuration.isAvailableForDisplay)
        .accessibilityLabel(folder.kind.actionsTitle)
    }
}

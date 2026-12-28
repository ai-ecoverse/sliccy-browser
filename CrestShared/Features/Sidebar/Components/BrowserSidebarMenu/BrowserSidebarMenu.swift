import SwiftUI

/// The menu of a sidebar's tab, folder or split, as the core answers it: the
/// same rows, order and wording on every platform. A row in the sidebar and a
/// chip across a bar both show it, each saying what it edits in place.
struct BrowserSidebarMenu: View {
    // MARK: - Variables

    let subject: BrowserSidebarMenuSubject
    let context: BrowserSidebarListContext
    let assignment: BrowserSpaceRuntimeAssignment
    let editing: BrowserSidebarMenuEditing
    var confirmDeletion: (() -> Void)? = nil

    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    /// What the sidebar knows this menu by while it is open.
    @State private var menuID = UUID()

    // MARK: - Actions - Presentation

    var body: some View {
        let host = BrowserSidebarMenuHost(
            context: context, assignment: assignment, layoutDirection: layoutDirection,
            allowsMultiSelection: capabilities.allowsMultiSelection, picksByTapping: capabilities.picksByTapping,
            sidebarInteraction: sidebarInteraction, editing: editing, confirmDeletion: confirmDeletion)
        rows(of: host)
            .tint(.primary)
            .onAppear { sidebarInteraction?.rowMenuDidOpen(menuID) }
            .onDisappear { sidebarInteraction?.rowMenuDidClose(menuID) }
    }

    @ViewBuilder private func rows(of host: BrowserSidebarMenuHost) -> some View {
        #if SLICCY && !os(macOS)
            // Sliccy Browser sends a tab to the Mac from beside its Copy Link URL.
            SliccyTabMenuRows(rows: host.rows(for: subject), browser: context.browser) { rows in
                CoreMenuRows(rows: rows, space: host.destination, choose: host.choose)
            }
        #else
            CoreMenuRows(rows: host.rows(for: subject), space: host.destination, choose: host.choose)
        #endif
    }
}

extension BrowserSidebarMenu {
    /// The menu of the folder `configuration` draws, editing it in place and
    /// raising its presentations through `interaction`.
    init(folderOf configuration: BrowserFolderGroupConfiguration, interaction: BrowserFolderGroupInteractionContext) {
        self.init(
            subject: .folder(configuration.folder.id), context: configuration.context,
            assignment: configuration.assignment,
            editing: BrowserSidebarMenuEditing(
                rename: interaction.beginRenaming,
                changeIcon: { interaction.isChoosingIcon.wrappedValue = true },
                changeColor: { interaction.isChoosingColor.wrappedValue = true },
                nameNestedFolder: interaction.nameNestedFolder),
            confirmDeletion: { interaction.isConfirmingDeletion.wrappedValue = true })
    }

    /// The menu of the split `configuration` draws, editing it in place
    /// through `interaction`.
    init(
        splitOf configuration: BrowserSidebarSplitGroupRowConfiguration,
        interaction: BrowserSidebarSplitGroupRowInteractionContext
    ) {
        self.init(
            subject: .split(configuration.groupID, firstMemberID: configuration.members.first?.id),
            context: configuration.context, assignment: configuration.assignment,
            editing: BrowserSidebarMenuEditing(
                rename: interaction.beginRenaming, changeIcon: interaction.beginChangingIcon,
                changeColor: interaction.beginChangingTint))
    }
}

import SwiftUI

/// Reconciles the selection and the tabs a Space's closed folders keep on
/// screen with its lists and residency, wherever its open tabs are drawn: in
/// the sidebar's list or across a bar. It works even when folder rows are not
/// mounted, and this leaf keeps that observation out of the scrolling row
/// hierarchy.
struct BrowserSidebarSelectionReconciler: View {
    let context: BrowserSidebarListContext
    let interaction: BrowserSidebarInteractionState

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: snapshot, initial: true) { _, _ in reconcile() }
            .onChange(of: interaction.sidebarReorderState.hasLiftInFlight) { _, isDragging in
                if !isDragging { reconcile() }
            }
    }

    private func reconcile() {
        let browser = context.browser
        interaction.sidebarSpaceAccess = context.spaceAccess
        if let workspace = browser.workspaceModel {
            interaction.pruneCollapsedFolders(
                keepingFoldersOf: workspace.spaces.models.filter { !context.spaceAccess.isLocked($0) })
        }
        let space = context.space
        guard browser.spaceModel(space.id) === space, !context.spaceAccess.isLocked(space) else { return }
        for folder in space.folders.models {
            let folderTabIDs = space.tabIDs(inFolder: folder.id)
            let loadedTabIDs = folderTabIDs.filter {
                context.pageAccess.containsResidentPageMatching(
                    BrowserTabRuntimeAssignment(tabID: $0, spaceID: space.id, profileID: space.profileID))
            }
            interaction.reconcileCollapsedFolder(
                BrowserFolderRuntimeAssignment(folderID: folder.id, spaceID: space.id, profileID: space.profileID),
                isExpanded: !folder.isCollapsed,
                selectedTabID: folderTabIDs.first { context.window.showsTab($0, in: space.id) },
                folderTabIDs: folderTabIDs,
                residentFolderTabIDs: folder.kind.keepsLoadedTabsWhenClosed ? loadedTabIDs : [],
                loadedFolderTabIDs: loadedTabIDs)
        }
        guard browser.selectedSpaceID == space.id,
            !interaction.sidebarReorderState.hasLiftInFlight
        else { return }
        browser.tabMultiSelection.reconcile(
            units: BrowserSidebarSelection.itemUnits(in: browser))
    }

    /// What reconciling reads, observed here rather than by any row: the
    /// Space's lists and folders, which of its tabs the window shows, whether
    /// it is shown and unlocked, and residency.
    private var snapshot: Snapshot {
        let space = context.space
        // A Sub-Space lists the pinned tabs its group shares in place of its own.
        let ownPins = space.sidebar.section(.pinned)
        let lists =
            [space.pinSource.sidebar.section(.pinned).rows]
            + space.sidebar.lists.filter { $0 !== ownPins }.map(\.rows)
        let listed = lists.flatMap { $0.flatMap(\.members) }
        return Snapshot(
            lists: lists,
            folders: space.folders.models.map { Snapshot.Folder(id: $0.id, isCollapsed: $0.isCollapsed) },
            shownTabIDs: listed.filter { context.window.showsTab($0, in: space.id) },
            isSavedTabsExpanded: space.settings.isSavedTabsExpanded,
            isSelected: context.window.shownSpaceID == space.id,
            isUnlocked: !context.spaceAccess.isLocked(space),
            residencyRevision: context.pageAccess.residencyRevision(),
            spaceIDs: context.browser.workspaceModel?.spaces.models.map(\.id) ?? [])
    }

    private struct Snapshot: Equatable {
        struct Folder: Equatable {
            let id: UUID
            let isCollapsed: Bool
        }
        let lists: [[SidebarRow]]
        let folders: [Folder]
        let shownTabIDs: [UUID]
        let isSavedTabsExpanded: Bool
        let isSelected: Bool
        let isUnlocked: Bool
        let residencyRevision: Int
        /// Evicted Space hosts still need their retained visibility pruned when
        /// Spaces disappear or access is revoked.
        let spaceIDs: [UUID]
    }
}

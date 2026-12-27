import Foundation

/// The archive, history, and downloads actions the sidebar's utility surfaces
/// perform, behind the one access guard they all share.
///
/// Every action re-reads the session at call time and refuses unless the Space
/// the caller named is still the selected, unlocked one it owns — the surfaces
/// hand out captured closures, and a Space can be reselected, relocked, deleted,
/// or have its profile replaced between the capture and the tap. Only the last
/// step of each action differs between the shells; that step comes from
/// `BrowserSidebarUtilityPlatformActions`.
@MainActor
struct BrowserSidebarUtilityCoordinator {
    let browser: BrowserStore
    let downloadCenter: BrowserDownloadCenter
    let spaceAccess: BrowserSpaceAccessController
    let platformActions: BrowserSidebarUtilityPlatformActions
    /// Whether the window shows the pane the utility surfaces open in; a
    /// window without it acknowledges no download nobody saw.
    var showsUtilityPane: @MainActor () -> Bool = { true }

    var selectedDownloads: [DownloadState] {
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space) else { return [] }
        return downloadCenter.items(for: space.profileID)
    }

    var actions: BrowserUtilityListActions {
        BrowserUtilityListActions(
            restoreArchivedTab: restoreArchivedTab,
            restoreSyncedTabs: restoreSyncedTabs,
            openHistoryEntry: openHistoryEntry,
            openDownload: openDownload,
            performDownloadAction: performDownloadAction
        )
    }

    func acknowledgeDownloads(ifPresented surface: BrowserUtilitySurface?) {
        guard surface?.reads(.downloads) == true, showsUtilityPane(), let space = browser.shownSpace,
            !spaceAccess.isLocked(space)
        else {
            return
        }
        downloadCenter.acknowledgeItems(for: space.profileID)
    }

    private func restoreArchivedTab(
        _ tabID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) {
        guard
            browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil,
            browser.restoreArchivedTab(tabID, matching: assignment)
        else { return }
        platformActions.selectRestoredTab(tabID)
    }

    private func restoreSyncedTabs(
        _ restore: SyncedTabRestore,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) {
        guard
            browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil,
            browser.restoreSyncedTabs(restore, matching: assignment)
        else { return }
        platformActions.selectRestoredTab(restore.tabID)
    }

    private func openHistoryEntry(
        _ entry: HistoryEntryState,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) {
        guard
            browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil,
            let url = URL(string: entry.url)
        else { return }
        platformActions.openHistoryEntry(url, assignment)
    }

    /// Hands the finished file of the download `downloadID` to `destination`,
    /// while the shown Space's profile still holds it.
    private func openDownload(
        _ downloadID: UUID, in destination: DownloadDestination, matching assignment: BrowserSpaceRuntimeAssignment
    ) {
        guard let space = browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess),
            let download = downloadCenter.item(downloadID), download.profileID == space.profileID
        else { return }
        platformActions.openFinishedDownload(download, destination)
    }

    /// Has the core carry `action` out on the download `downloadID`, unless
    /// the Space may not show it or its row no longer offers the action.
    private func performDownloadAction(
        _ downloadID: UUID, _ action: DownloadRowAction, matching assignment: BrowserSpaceRuntimeAssignment
    ) {
        guard browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil else { return }
        let choice = DownloadMenuChoice(
            workspaceID: browser.family.workspaceID, spaceID: assignment.spaceID, downloadID: downloadID,
            action: action)
        downloadCenter.send(
            ChooseMenuEntry(
                choice: .downloadMenuChoice(choice),
                context: CommandContext(
                    windowID: browser.windowID, layoutDirection: .leftToRight, fromKeys: false), surface: nil))
    }
}

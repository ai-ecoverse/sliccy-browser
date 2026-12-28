import Foundation

struct BrowserUtilityListActions {
    var restoreArchivedTab: (UUID, BrowserSpaceRuntimeAssignment) -> Void = { _, _ in }
    var restoreSyncedTabs: (SyncedTabRestore, BrowserSpaceRuntimeAssignment) -> Void = { _, _ in }
    var openHistoryEntry: (HistoryEntryState, BrowserSpaceRuntimeAssignment) -> Void = { _, _ in }
    var openDownload: (UUID, DownloadDestination, BrowserSpaceRuntimeAssignment) -> Void = { _, _, _ in }
    var performDownloadAction: (UUID, DownloadRowAction, BrowserSpaceRuntimeAssignment) -> Void = { _, _, _ in }
}

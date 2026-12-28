import Foundation

extension DownloadsRemoved {
    @MainActor func apply(to state: CoreState) {
        let removed = Set(downloadIDs)
        state.downloadRows.removeAll { removed.contains($0.download.id) }
    }
}

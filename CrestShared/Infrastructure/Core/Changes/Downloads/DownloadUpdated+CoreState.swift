import Foundation

extension DownloadUpdated: FollowedChange {
    @MainActor func apply(to state: CoreState) {
        if let index = state.downloadRows.firstIndex(where: { $0.download.id == row.download.id }) {
            state.downloadRows[index] = row
        } else {
            state.downloadRows.insert(row, at: min(max(position, 0), state.downloadRows.count))
        }
    }
}

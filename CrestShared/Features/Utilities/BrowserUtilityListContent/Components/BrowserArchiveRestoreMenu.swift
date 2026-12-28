import SwiftUI

// MARK: - Types

/// Recycled rows can move between lists. Refresh their menu actions only
/// when their owner changes or a pending query makes the actions unavailable.
struct BrowserLibraryRowActions: Equatable {
    let assignment: BrowserSpaceRuntimeAssignment
    let surface: BrowserUtilitySurface
    let remove: @MainActor (LibrarySelection) -> Void
    let filter: @MainActor (String, Bool) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.assignment == rhs.assignment && lhs.surface == rhs.surface
    }
}

extension EnvironmentValues {
    @Entry var libraryRowActions: BrowserLibraryRowActions?
}

/// A combined row still restores the archived tab. Each of its records has
/// a separate removal action. Keep the download's native file actions.
struct BrowserArchiveRestoreMenu: ViewModifier {
    let item: BrowserUtilityListItem
    let assignment: BrowserSpaceRuntimeAssignment
    let actions: BrowserUtilityListActions

    @Environment(\.libraryRowActions) private var library

    func body(content: Content) -> some View {
        content.contextMenu {
            Group {
                if case .archive(_, let restore?, _, _) = item {
                    Button(
                        String(localized: "Restore All \(restore.count) Tabs from This Sync"),
                        systemImage: "arrow.uturn.backward"
                    ) {
                        actions.restoreSyncedTabs(restore, assignment)
                    }
                }
                if let host {
                    Button("Only \(host)", systemImage: "globe") { library?.filter(host, false) }
                    Button("Exclude \(host)", systemImage: "minus.circle") { library?.filter(host, true) }
                }
                Divider()
                switch item {
                case .archive(let entry, _, let history, let visits):
                    Button("Remove from Archive", systemImage: "archivebox", role: .destructive) {
                        clear(archive: [LibraryRecord(id: entry.tab.id, date: entry.archivedAt)])
                    }
                    if history != nil { removeHistory(visits) }
                case .history(let entry):
                    removeHistory([LibraryRecord(id: entry.id, date: entry.lastVisitedAt)])
                case .download(let row):
                    if !row.download.phase.isLive {
                        Button("Remove from Downloads", systemImage: "trash", role: .destructive) {
                            actions.performDownloadAction(row.download.id, .remove, assignment)
                        }
                    }
                }
            }
            .crestMenuActionLabelStyle()
        }
    }

    private var host: String? {
        switch item {
        case .history(let visit): URL(string: visit.url)?.host
        case .archive(let archived, _, _, _): archived.tab.url.flatMap { URL(string: $0)?.host }
        case .download(let row): row.download.sourceHost
        }
    }

    /// Removes every visit a row stands for: in All, an archived page's row
    /// holds each visit that joined it.
    private func removeHistory(_ visits: [LibraryRecord]) -> some View {
        Button("Remove from History", systemImage: "clock.arrow.circlepath", role: .destructive) {
            clear(history: visits)
        }
    }

    private func clear(history: [LibraryRecord] = [], archive: [LibraryRecord] = []) {
        library?.remove(
            LibrarySelection(profileID: assignment.profileID, history: history, archive: archive, downloads: []))
    }
}

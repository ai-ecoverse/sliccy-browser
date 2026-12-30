import SwiftUI

// MARK: - Types

/// What the menus of a Library list's rows act on. Recycled rows can move
/// between lists, so this changes only when their owner does or a pending
/// query makes the menus unavailable.
struct BrowserLibraryRowActions: Equatable {
    let browser: BrowserStore
    let assignment: BrowserSpaceRuntimeAssignment
    let surface: BrowserUtilitySurface
    /// Narrows the list to a website, or leaves the website out.
    let filter: @MainActor (LibraryChip) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.browser === rhs.browser && lhs.assignment == rhs.assignment && lhs.surface == rhs.surface
    }
}

extension EnvironmentValues {
    @Entry var libraryRowActions: BrowserLibraryRowActions?
}

/// The context menu of a row or tile of the Library, which the core lays out
/// for the records the row holds and the list it stands in.
struct BrowserLibraryRowMenu: ViewModifier {
    // MARK: - Variables

    let item: BrowserUtilityListItem

    @Environment(\.libraryRowActions) private var library

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.contextMenu {
            if let library { rows(in: library) }
        }
    }

    @ViewBuilder private func rows(in library: BrowserLibraryRowActions) -> some View {
        switch item {
        case .archive(let entry, _, _, let visits):
            page(history: visits, archive: LibraryRecord(id: entry.tab.id, date: entry.archivedAt), in: library)
        case .history(let entry):
            page(history: [LibraryRecord(id: entry.id, date: entry.lastVisitedAt)], archive: nil, in: library)
        case .download(let row):
            CoreMenuContent(browser: library.browser, assignment: library.assignment, follow: follow) { _ in
                DownloadRowMenu(
                    workspaceID: library.browser.family.workspaceID, windowID: library.browser.windowID,
                    spaceID: library.assignment.spaceID, downloadID: row.download.id, surface: library.surface.core)
            }
        }
    }

    /// The menu of a page's row, which in All can hold an archived tab and
    /// every visit that joined it.
    private func page(
        history: [LibraryRecord], archive: LibraryRecord?, in library: BrowserLibraryRowActions
    ) -> some View {
        CoreMenuContent(browser: library.browser, assignment: library.assignment, follow: follow) { _ in
            LibraryRowMenu(
                workspaceID: library.browser.family.workspaceID, windowID: library.browser.windowID,
                spaceID: library.assignment.spaceID, surface: library.surface.core, history: history,
                archive: archive)
        }
    }

    // MARK: - Actions - Following

    /// Filters the list the row stands in, which holds its own filters.
    private func follow(_ action: PlatformAction) {
        if case .chooseUtilityFilter(let chosen) = action, let website = chosen.website { library?.filter(website) }
    }
}

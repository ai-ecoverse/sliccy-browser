import Foundation

/// An ordered run of sidebar rows that a lifted item can be inserted into.
///
/// Folders and tabs are separate sections even where they render in the same
/// visual column, because a folder reorders among its siblings while a tab
/// reorders among the tabs of a placement.
struct BrowserSidebarReorderSection: Hashable, Sendable {
    // MARK: - Types

    private enum Identity: Hashable, Sendable {
        case tabs(placement: TabPlacement, folderID: UUID?)
        case folders(parentID: UUID?)
    }

    // MARK: - Variables

    private let identity: Identity
    /// The folder whose inside this run is, or nil for a run at the top level.
    let parentFolderID: UUID?
    /// A section of tabs that lays out as a grid orders on both axes.
    let usesGridOrdering: Bool
    /// The run as the core carries rows in it.
    let carrySection: CarrySection

    /// Grids insert between columns, so their drop indicator is vertical.
    var flowsHorizontally: Bool { usesGridOrdering }

    /// How the sidebar lays the run's rows out: its pinned tabs as a grid,
    /// and every other run as a list down.
    var arrangement: CarryArrangement { usesGridOrdering ? .grid : .listDown }

    // MARK: - Actions - Factories

    static func tabs(placement: TabPlacement, folderID: UUID?) -> Self {
        Self(
            identity: .tabs(placement: placement, folderID: folderID),
            parentFolderID: folderID,
            usesGridOrdering: placement.isGrid,
            carrySection: .carryTabsSection(CarryTabsSection(placement: placement, folderID: folderID))
        )
    }

    static func folders(parentID: UUID?) -> Self {
        Self(
            identity: .folders(parentID: parentID),
            parentFolderID: parentID,
            usesGridOrdering: false,
            carrySection: .carryFoldersSection(CarryFoldersSection(parentID: parentID))
        )
    }

    // MARK: - Actions - Equality

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.identity == rhs.identity
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(identity)
    }
}

extension CarryTabsSection {
    // MARK: - Variables

    /// The run of tabs the list holds.
    var reorderSection: BrowserSidebarReorderSection { .tabs(placement: placement, folderID: folderID) }
}

extension CarryFoldersSection {
    // MARK: - Variables

    /// The run of folders the list holds.
    var reorderSection: BrowserSidebarReorderSection { .folders(parentID: parentID) }
}

extension CarrySection {
    // MARK: - Variables

    /// The run the sidebar draws the list as.
    var reorderSection: BrowserSidebarReorderSection {
        switch self {
        case .carryTabsSection(let section): section.reorderSection
        case .carryFoldersSection(let section): section.reorderSection
        }
    }
}

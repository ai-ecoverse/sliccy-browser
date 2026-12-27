import Foundation

/// One entry of the open tabs across a bar, as the strip draws it: a tab, a
/// folder with what its band shows, or a split; and the entry the core shares
/// the strip's room among, `LayoutStripEntry`.
struct BrowserLayoutStripItem: Identifiable, Equatable {
    // MARK: - Variables

    let row: SidebarRow
    /// What a folder shows on its band after its heading, in order:
    /// everything it holds while it stands open, or the tabs it keeps on
    /// screen while it is closed, as in the sidebar.
    let items: [BrowserLayoutStripItem]
    /// Whether a folder stands open, all it holds in the row.
    let isOpen: Bool
    /// Whether a closed folder around this one draws it only as the way to
    /// the tabs that folder keeps.
    let isInClosedFolder: Bool
    /// The entry the core fits the strip's room to.
    let entry: LayoutStripEntry

    var id: UUID { row.id }

    /// Whether a folder's heading leads a band: while it stands open, or
    /// keeps tabs on screen while it is closed.
    var leadsBand: Bool { isOpen || !items.isEmpty }

    /// The folders that stand open in the row: the entry's own, and those on
    /// its band.
    var openFolderIDs: [UUID] { (isOpen ? [id] : []) + items.flatMap(\.openFolderIDs) }

    // MARK: - Actions - Making

    /// A tab's own chip.
    static func tab(_ row: SidebarRow) -> Self {
        Self(row: row, items: [], isOpen: false, isInClosedFolder: false, entry: .layoutStripTab(LayoutStripTab()))
    }

    /// A folder's heading, `titledWidth` wide with its name, and what its
    /// band shows after it.
    static func folder(
        _ row: SidebarRow, items: [Self], isOpen: Bool, isInClosedFolder: Bool, titledWidth: CGFloat
    ) -> Self {
        let folder = LayoutStripFolder(
            id: row.id, titledWidth: Double(titledWidth), isOpen: isOpen, items: items.map(\.entry))
        return Self(
            row: row, items: items, isOpen: isOpen, isInClosedFolder: isInClosedFolder,
            entry: .layoutStripFolder(folder))
    }

    /// A split's outline, its stacked icons and its tabs.
    static func split(_ row: SidebarRow, isCollapsed: Bool) -> Self {
        let split = LayoutStripSplit(tabs: row.members.count, isCollapsed: isCollapsed)
        return Self(
            row: row, items: [], isOpen: false, isInClosedFolder: false, entry: .layoutStripSplit(split))
    }

    // MARK: - Actions - Reading

    /// Whether the entry is the chip `id` or shows it on its band.
    func holds(_ id: UUID) -> Bool {
        self.id == id || items.contains { $0.holds(id) }
    }
}

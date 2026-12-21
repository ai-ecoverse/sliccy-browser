import SwiftUI

/// One row of the Mac's native sidebar list, in the order the list stacks
/// them: the saved section's rows, the seam with its controls, the new-tab
/// row, then the current section's rows. SwiftUI draws each one; the list
/// lays them out and moves them.
struct SidebarListEntry: Identifiable {
    // MARK: - Types

    /// What the list keys an entry under, across the changes that move it.
    enum ID: Hashable {
        case item(BrowserSidebarReorderItemID)
        case seam
        case newTab
        case savedEnd
        case currentEnd
    }

    /// What the entry draws. Two are equal when they hand their views the
    /// same objects and values, so the list draws again only an entry whose
    /// content changed.
    enum Content: Equatable {
        case item(BrowserSidebarListItem)
        case seam(isSavedTabsExpanded: Bool)
        case newTab
        /// The band a section keeps past its rows, which takes a drop aimed
        /// past the last of them.
        case band(height: CGFloat)
    }

    /// Entries of one key are as tall as each other, so the list measures a
    /// key once rather than every entry. A folder and a split, which open
    /// and close, each keep a height of their own.
    enum HeightKey: Hashable {
        case tab(depth: Int)
        case split(UUID)
        case folder(UUID)
        case seam(isSavedTabsExpanded: Bool)
        case newTab
        case band(CGFloat)
    }

    /// Rows of one kind share their SwiftUI views' shape, so a cell that
    /// drew one draws the next by updating them.
    enum ReuseKind: Hashable {
        case tab
        case split
        case folder
        case other
    }

    /// The room a lift's gap makes at an entry: above it, below it, or
    /// inside it, as a section's band grows to hold an empty run's gap.
    struct GapRoom: Equatable {
        var above: CGFloat = 0
        var within: CGFloat = 0
        var below: CGFloat = 0
    }

    // MARK: - Static Variables

    /// The room the list keeps between the saved section, the seam and the
    /// current section, as a stack keeps between its children.
    private static let sectionSpacing = CrestSpacing.small

    // MARK: - Variables

    let id: ID
    let content: Content
    /// The run of rows a drag orders the entry among, or nil for an entry
    /// that takes no part in reordering.
    let section: BrowserSidebarReorderSection?
    /// The room above the entry, which belongs to no row.
    var spacingBefore: CGFloat = 0

    var heightKey: HeightKey {
        switch content {
        case .item(let item):
            switch item.content {
            case .tab: .tab(depth: item.depth)
            case .split(let group, _): .split(group)
            case .folder(let folder): .folder(folder.id)
            }
        case .seam(let isSavedTabsExpanded): .seam(isSavedTabsExpanded: isSavedTabsExpanded)
        case .newTab: .newTab
        case .band(let height): .band(height)
        }
    }

    var reuseKind: ReuseKind {
        switch content {
        case .item(let item):
            switch item.content {
            case .tab: .tab
            case .split: .split
            case .folder: .folder
            }
        default: .other
        }
    }

    /// The item the entry stands for, when it is one of the Space's rows.
    var item: BrowserSidebarListItem? {
        if case .item(let item) = content { item } else { nil }
    }

    /// Whether the entry sizes itself, as a folder, a split and the seam do,
    /// rather than taking the height the list measured once for its kind.
    var tracksSize: Bool {
        switch content {
        case .item(let item): !item.isTabRow
        case .seam: true
        case .newTab, .band: false
        }
    }

    /// The tab row the list stands in place, which a lift's gap opens beside
    /// and which closes up when a lift carries it. A folder or a split does
    /// both inside itself.
    private var placedTabRow: BrowserSidebarReorderItemID? {
        guard let item, item.isTabRow else { return nil }
        return item.id
    }

    /// Whether the entry is the band a section keeps past its rows, where an
    /// empty run's gap opens.
    private var isBand: Bool {
        if case .band = content { true } else { false }
    }

    // MARK: - Actions - Lifting

    /// The room `drag`'s gap makes at the entry.
    func gapRoom(in drag: SidebarListView.DragLayout) -> GapRoom {
        guard let section, let gap = drag.gaps[section] else { return GapRoom() }
        switch gap.anchor {
        case .before(let id) where id == placedTabRow: return GapRoom(above: gap.height)
        case .after(let id) where id == placedTabRow: return GapRoom(below: gap.height)
        case .emptySection(let empty, _) where empty == section && isBand: return GapRoom(within: gap.height)
        default: return GapRoom()
        }
    }

    /// Whether `drag` carries the entry, so its place closes up.
    func isCarried(by drag: SidebarListView.DragLayout) -> Bool {
        placedTabRow.map { drag.liftedIDs.contains($0) } ?? false
    }

    // MARK: - Actions - Reading

    /// The entries `context`'s Space shows, as the shared list composes them.
    /// Reading them observes everything they are made from.
    @MainActor
    static func entries(of context: BrowserSidebarListContext) -> [SidebarListEntry] {
        let space = context.space
        let metrics = context.capabilities.tabListMetrics
        let isSavedTabsExpanded = space.settings.isSavedTabsExpanded
        var entries: [SidebarListEntry] = []
        if isSavedTabsExpanded {
            let section = BrowserSidebarReorderSection.tabs(placement: .saved, folderID: nil)
            let items = BrowserSidebarListItem.items(of: space.sidebar.section(.saved), in: space)
            entries += items.map { SidebarListEntry(id: .item($0.id), content: .item($0), section: section) }
            // A Space whose every saved tab lives in a folder still has an
            // unfiled run, which needs a band to aim at.
            if !items.contains(where: { $0.firstTabID != nil }) {
                entries.append(
                    SidebarListEntry(
                        id: .savedEnd, content: .band(height: metrics.savedSectionEndBandHeight), section: section))
            }
        }
        entries.append(
            SidebarListEntry(
                id: .seam, content: .seam(isSavedTabsExpanded: isSavedTabsExpanded), section: nil,
                spacingBefore: entries.isEmpty ? 0 : sectionSpacing))
        let current = BrowserSidebarReorderSection.tabs(placement: .current, folderID: nil)
        entries.append(
            SidebarListEntry(id: .newTab, content: .newTab, section: current, spacingBefore: sectionSpacing))
        let items = BrowserSidebarListItem.items(of: space.sidebar.section(.current), in: space)
        entries += items.map { SidebarListEntry(id: .item($0.id), content: .item($0), section: current) }
        // A cleared list keeps a band under the new-tab row for the
        // insertion line to stand in.
        if items.isEmpty {
            entries.append(
                SidebarListEntry(
                    id: .currentEnd, content: .band(height: metrics.sectionEndBandHeight), section: current))
        }
        return entries
    }

    /// What decides how tall a folder entry draws, or nil for any other
    /// entry: whether the folder and each folder inside it is open, what
    /// each holds, and the tabs a closed one keeps on screen. Reading it
    /// observes all of that, so a folder that changes out of view, where no
    /// row reports its height, still reaches the list.
    @MainActor
    func folderShape(in space: SpaceModel, interaction: BrowserSidebarInteractionState) -> Int? {
        guard case .item(let item) = content, case .folder(let folder) = item.content else { return nil }
        var hasher = Hasher()
        var visited = Set<UUID>()
        Self.combineShape(of: folder, in: space, interaction: interaction, into: &hasher, visited: &visited)
        return hasher.finalize()
    }

    @MainActor
    private static func combineShape(
        of folder: FolderStateModel, in space: SpaceModel, interaction: BrowserSidebarInteractionState,
        into hasher: inout Hasher, visited: inout Set<UUID>
    ) {
        guard visited.insert(folder.id).inserted else { return }
        let visibility = interaction.collapsedFolderVisibility(
            for: BrowserFolderRuntimeAssignment(folderID: folder.id, spaceID: space.id, profileID: space.profileID)
        ).state
        hasher.combine(folder.id)
        hasher.combine(folder.isCollapsed)
        hasher.combine(visibility.isOpenInClosedFolder)
        hasher.combine(visibility.keptTabIDs)
        for row in space.sidebar.inside(folder.id).rows {
            hasher.combine(row.id)
            hasher.combine(row.members)
            guard row.kind.opensList, let child = space.folders.model(row.id) else { continue }
            combineShape(of: child, in: space, interaction: interaction, into: &hasher, visited: &visited)
        }
    }
}

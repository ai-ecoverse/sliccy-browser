import Foundation

/// Something the sidebar can reorder in place. Tabs, folders, and split groups
/// share the same lift, displacement, and drop-indicator machinery; only the
/// committed move differs.
enum BrowserSidebarReorderItem: Equatable, Sendable {
    case tab(BrowserTabDragItem)
    case folder(BrowserFolderDragItem)
    /// The group header moves all members together.
    case splitGroup(BrowserSplitGroupDragItem)

    // MARK: - Variables

    /// The item's payload, which carries every rule that differs by kind.
    var dragged: any BrowserSidebarDraggedItem {
        switch self {
        case .tab(let item): item
        case .folder(let item): item
        case .splitGroup(let item): item
        }
    }

    var id: BrowserSidebarReorderItemID { dragged.rowID }

    var selection: BrowserCapturedSelection? { dragged.selection }

    /// How many tabs a lift of several picked rows carries, or one for a row by
    /// itself.
    var carriedCount: Int {
        let rows = selectionRowIDs.count
        guard let selection, rows > 1 else { return 1 }
        return max(rows, selection.ids.count)
    }

    var selectionRowIDs: Set<BrowserSidebarReorderItemID> {
        guard let selection else { return [id] }
        let members = Dictionary(uniqueKeysWithValues: selection.members.map { ($0.id, $0) })
        return Set(
            selection.rootItems.map {
                switch $0 {
                case .folder(let id): return .folder(id)
                case .tab(let id):
                    if let member = members[id], let group = member.splitGroupID, member.placement.holdsSplits {
                        return .splitGroup(group)
                    }
                    return .tab(id)
                }
            })
    }

    var spaceAssignment: BrowserSpaceRuntimeAssignment { dragged.spaceAssignment }

    /// The tabs and folders lifting the row alone picks: a tab, every member
    /// of a split, or a folder with all it holds.
    var rowPicks: (tabIDs: [UUID], folderIDs: [UUID]) { dragged.rowPicks }

    /// The pick that stands for the row in the window's selection: the tab,
    /// the first member of a split, or the folder.
    var firstSelectionID: BrowserSelectionItemID? { dragged.firstSelectionID }

    /// The row as the core carries it.
    var carried: CarriedItem { dragged.carried }

    /// Whether a folder's header wears an outline around the whole row when
    /// this lift would land inside it.
    var showsFolderNestOutline: Bool { dragged.showsFolderNestOutline }

    // MARK: - Actions - Lifting

    /// The item lifted with the window's selection `request`.
    func selecting(_ request: BrowserCapturedSelection?) -> Self {
        dragged.selecting(request)
    }

    /// The selection lifting the row alone carries, from what the core says
    /// its picks hold, `selected`, or nil when the row no longer stands for
    /// it. A split row lifts the run it stood for; one the Space no longer
    /// holds as that split plans nothing. A folder lifted with the tabs it
    /// held then drops only while it holds them still; the core refuses a
    /// selection whose tabs changed.
    func rowSelection(from selected: SelectedTabs) -> TabSelection? {
        dragged.rowSelection(from: selected)
    }

    /// Whether the row still stands in `space` where it was lifted from, in
    /// `section` and inside `parentItemID`'s row: the Space still lists it
    /// there, and a split still holds the members it stood for.
    @MainActor
    func stands(
        in space: SpaceModel, section: BrowserSidebarReorderSection, parentItemID: BrowserSidebarReorderItemID?
    ) -> Bool {
        dragged.stands(in: space, section: section, parentItemID: parentItemID)
    }
}

/// Identity for a reorderable row, so one registry can hold tabs, folders, and
/// split groups.
enum BrowserSidebarReorderItemID: Hashable, Sendable {
    case tab(UUID)
    case folder(UUID)
    case splitGroup(UUID)

    // MARK: - Initializers

    /// The row the core names `key`.
    init(_ key: CarryRowId) {
        self = key.kind.opensList ? .folder(key.id) : key.kind.groupsTabs ? .splitGroup(key.id) : .tab(key.id)
    }

    // MARK: - Variables

    /// The row as the core names it.
    var key: CarryRowId {
        switch self {
        case .tab(let id): CarryRowId(kind: .tab, id: id)
        case .folder(let id): CarryRowId(kind: .folder, id: id)
        case .splitGroup(let id): CarryRowId(kind: .split, id: id)
        }
    }

    var folderID: UUID? {
        guard case .folder(let id) = self else { return nil }
        return id
    }

    var tabID: UUID? {
        guard case .tab(let id) = self else { return nil }
        return id
    }

    /// The identity the core's sidebar outline gives this row.
    var rowID: UUID {
        switch self {
        case .tab(let id), .folder(let id), .splitGroup(let id): id
        }
    }
}

import Foundation

/// What the sidebar reads out of a Space's outline beyond one list: a split's
/// members, the row a tab shows in, and the folders a menu offers. Each walk
/// observes the lists it reads.
extension SpaceModel {
    // MARK: - Types

    /// A folder a menu offers, with the folders around it named in its title.
    struct FolderChoice: Identifiable {
        let folder: FolderStateModel
        let pathTitle: String

        var id: UUID { folder.id }
    }

    // MARK: - Actions - Reading

    /// The rows the sidebar's list draws, from its top: the saved section
    /// while it is open, then the open one, each with the inside of every open
    /// folder. Open tabs that stand as cards list no folder's inside: a group
    /// is one card.
    func listedRows(showsSavedTabs: Bool, showsCards: Bool = false) -> [SidebarRow] {
        (showsSavedTabs ? listedRows(in: .saved) : [])
            + (showsCards ? sidebar.section(.current).rows : listedRows(in: .current))
    }

    /// The rows of one section, each with the inside of every open folder.
    func listedRows(in section: TabPlacement) -> [SidebarRow] {
        func walk(_ list: SidebarListModel) -> [SidebarRow] {
            list.rows.flatMap { row in
                let isOpen = row.kind.opensList && folders.model(row.id)?.isCollapsed == false
                return [row] + (isOpen ? walk(sidebar.inside(row.id)) : [])
            }
        }
        return walk(sidebar.section(section))
    }

    /// Where among `rows` the list draws the tab: in its own row or its
    /// split's, or in the folder around it that hides them, as a closed one
    /// or a card does. Nil when none of them draws it.
    func place(of tab: TabStateModel, in rows: [SidebarRow]) -> Int? {
        rows.firstIndex { $0.id == tab.id || $0.members.contains(tab.id) }
            ?? folderChain(from: tab.folderID).lazy
            .compactMap { folder in rows.firstIndex { $0.id == folder.id } }.first
    }

    /// The members of the split the sidebar shows as one row, in order, or
    /// none when it shows no such row.
    func splitMembers(of groupID: UUID) -> [TabStateModel] {
        for list in sidebar.lists {
            if let row = list.rows.first(where: { $0.id == groupID && $0.kind.groupsTabs }) {
                return row.members.compactMap { tabs.model($0) }
            }
        }
        return []
    }

    /// The split the sidebar shows the tab in as one row, or nil when it shows
    /// the tab alone.
    func shownSplit(containing tabID: UUID) -> UUID? {
        guard let groupID = tabs.model(tabID)?.splitGroupID else { return nil }
        return splitMembers(of: groupID).contains { $0.id == tabID } ? groupID : nil
    }

    /// The folders of `sections`, in the order the sidebar lists them, each
    /// titled with the path of folders that holds it.
    func folderChoices(in sections: [TabPlacement]) -> [FolderChoice] {
        var choices: [FolderChoice] = []
        func walk(_ list: SidebarListModel, path: String?) {
            for row in list.rows where row.kind.opensList {
                guard let folder = folders.model(row.id) else { continue }
                let title = path.map { "\($0) › \(folder.title)" } ?? folder.title
                choices.append(FolderChoice(folder: folder, pathTitle: title))
                walk(sidebar.inside(folder.id), path: title)
            }
        }
        for section in sections { walk(sidebar.section(section), path: nil) }
        return choices
    }

    /// The folders inside the folder, however deep, in the order the sidebar
    /// lists them.
    func folderChoices(inside folderID: UUID) -> [FolderChoice] {
        var choices: [FolderChoice] = []
        var visited: Set<UUID> = [folderID]
        func walk(_ list: SidebarListModel, path: String) {
            for row in list.rows where row.kind.opensList && visited.insert(row.id).inserted {
                guard let folder = folders.model(row.id) else { continue }
                let title = "\(path) › \(folder.title)"
                choices.append(FolderChoice(folder: folder, pathTitle: title))
                walk(sidebar.inside(folder.id), path: title)
            }
        }
        walk(sidebar.inside(folderID), path: folders.model(folderID)?.title ?? "")
        return choices
    }

    /// The folder and the folders around it, nearest first, or none for a tab
    /// or a folder that sits in no folder.
    func folderChain(from folderID: UUID?) -> [FolderStateModel] {
        var chain: [FolderStateModel] = []
        var visited: Set<UUID> = []
        var next = folderID
        while let id = next, visited.insert(id).inserted, let folder = folders.model(id) {
            chain.append(folder)
            next = folder.parentID
        }
        return chain
    }

    /// The rows `list` shows, or, inside a closed folder, those on the way to
    /// the tabs it keeps on screen, `kept`.
    func rows(of list: SidebarListModel, keeping kept: Set<UUID>?) -> [SidebarRow] {
        guard let kept else { return list.rows }
        return list.rows.filter { row in
            !kept.isDisjoint(with: row.kind.opensList ? tabIDs(inFolder: row.id) : row.members)
        }
    }

    /// Every tab the folder holds, however deep, in the order the sidebar
    /// lists them.
    func tabIDs(inFolder folderID: UUID) -> [UUID] {
        var result: [UUID] = []
        var visited: Set<UUID> = []
        func walk(_ folderID: UUID) {
            guard visited.insert(folderID).inserted else { return }
            for row in sidebar.inside(folderID).rows {
                if row.kind.opensList { walk(row.id) } else { result.append(contentsOf: row.members) }
            }
        }
        walk(folderID)
        return result
    }
}

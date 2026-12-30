import Foundation

/// The tab, folder or split a sidebar menu is for: what the core is asked for
/// its menu, and the item that stands for it in the window's selection.
struct BrowserSidebarMenuSubject {
    // MARK: - Variables

    /// The item whose membership in the selection turns the menu into the
    /// selection's own.
    let item: BrowserSelectionItemID?
    private let ask: @MainActor (BrowserSidebarMenuHost) -> MenuAnswer?

    // MARK: - Initializers

    private init(item: BrowserSelectionItemID?, ask: @escaping @MainActor (BrowserSidebarMenuHost) -> MenuAnswer?) {
        self.item = item
        self.ask = ask
    }

    static func tab(_ tabID: UUID) -> BrowserSidebarMenuSubject {
        BrowserSidebarMenuSubject(item: .tab(tabID)) { host in
            let context = host.context
            return try? context.browser.core.query(
                TabContextMenu(
                    workspaceID: context.browser.family.workspaceID, windowID: context.browser.windowID,
                    spaceID: host.assignment.spaceID, tabID: tabID, layoutDirection: host.direction,
                    isShared: context.takesPartInTabSharing(tabID), isNativeResident: context.isLoaded(tabID),
                    surface: host.surface))
        }
    }

    static func folder(_ folderID: UUID) -> BrowserSidebarMenuSubject {
        BrowserSidebarMenuSubject(item: .folder(folderID)) { host in
            let browser = host.context.browser
            return try? browser.core.query(
                FolderContextMenu(
                    workspaceID: browser.family.workspaceID, windowID: browser.windowID,
                    spaceID: host.assignment.spaceID, folderID: folderID, surface: host.surface))
        }
    }

    /// The split `groupID`, whose first member stands for it in the selection.
    static func split(_ groupID: UUID, firstMemberID: UUID?) -> BrowserSidebarMenuSubject {
        BrowserSidebarMenuSubject(item: firstMemberID.map(BrowserSelectionItemID.tab)) { host in
            let browser = host.context.browser
            return try? browser.core.query(
                SplitGroupContextMenu(
                    workspaceID: browser.family.workspaceID, windowID: browser.windowID,
                    spaceID: host.assignment.spaceID, groupID: groupID, surface: host.surface))
        }
    }

    // MARK: - Actions - Asking

    /// The rows the core answers for the subject alone, as `host` shows them.
    @MainActor func rows(on host: BrowserSidebarMenuHost) -> [MenuRow] { ask(host)?.rows ?? [] }
}

import Foundation

// The actions a menu's row takes on the row itself, where it stands.

extension BeginTabRename {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.rename() }
}

extension BeginSavedAddressEdit {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.editAddress(address) }
}

extension PickTabIcon {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.changeIcon() }
}

extension BeginFolderRename {
    /// Names the menu's own folder, or one its row has just made: inside the
    /// menu's folder, or anywhere the sidebar lists.
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) {
        let space = turn.context.space
        if case .folderMenuChoice(let choice) = turn.choice {
            let editing = turn.host.editing
            if choice.folderID == folderID { editing.rename() } else { editing.nameNestedFolder(folderID) }
        } else {
            turn.host.sidebarInteraction?.beginRenaming(folder: folderID, in: space)
        }
    }
}

extension PickFolderIcon {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.changeIcon() }
}

extension PickFolderColor {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.changeColor() }
}

extension ConfirmDeleteFolder {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.confirmDeletion?() }
}

extension BeginSplitGroupRename {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.rename() }
}

extension PickSplitGroupIcon {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.changeIcon() }
}

extension PickSplitGroupColor {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.host.editing.changeColor() }
}

import Foundation

extension PlatformAction {
    /// Performs an action a sidebar menu's row asks of the window. No row of
    /// these menus asks for any other, so one that does stops a debug build
    /// rather than showing a row that does nothing.
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) {
        switch self {
        // The window's performer does these, wherever they were asked.
        case .copyLinkURLs where turn.browser.hasActionPerformer,
            .returnHostTabToSavedAddress where turn.browser.hasActionPerformer:
            break
        case .addFolderToSidebarSelection(let action): action.perform(on: turn)
        case .addTabToSidebarSelection(let action): action.perform(on: turn)
        case .beginFolderRename(let action): action.perform(on: turn)
        case .beginSavedAddressEdit(let action): action.perform(on: turn)
        case .beginSplitGroupRename(let action): action.perform(on: turn)
        case .beginTabRename(let action): action.perform(on: turn)
        case .confirmDeleteFolder(let action): action.perform(on: turn)
        case .copyLinkURLs(let action): action.perform(on: turn)
        case .pickFolderColor(let action): action.perform(on: turn)
        case .pickFolderIcon(let action): action.perform(on: turn)
        case .pickSplitGroupColor(let action): action.perform(on: turn)
        case .pickSplitGroupIcon(let action): action.perform(on: turn)
        case .pickTabIcon(let action): action.perform(on: turn)
        case .refreshHostPageIcon(let action): action.perform(on: turn)
        case .returnHostTabToSavedAddress(let action): action.perform(on: turn)
        case .selectAllSidebarItems(let action): action.perform(on: turn)
        case .stopHostTabSharing(let action): action.perform(on: turn)
        // The window, its store and its pages follow these, which a row whose
        // pages were asked first asks for later.
        case .clearSidebarSelection, .offerClearUndo, .reselectSidebarItems, .showRejectionNotice, .unloadHostTabs:
            break
        default: assertionFailure("No sidebar menu performs \(self).")
        }
    }
}

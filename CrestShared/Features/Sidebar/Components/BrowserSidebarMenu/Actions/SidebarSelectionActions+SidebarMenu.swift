import Foundation

// The actions a menu's row takes on the window's sidebar selection.

extension AddTabToSidebarSelection {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) {
        turn.addToSelection(.tab(tabID))
    }
}

extension AddFolderToSidebarSelection {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) {
        turn.addToSelection(.folder(folderID))
    }
}

extension SelectAllSidebarItems {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) {
        BrowserSidebarSelection.selectAll(in: turn.browser, spaceID: spaceID, sections: sections.map(Set.init))
    }
}

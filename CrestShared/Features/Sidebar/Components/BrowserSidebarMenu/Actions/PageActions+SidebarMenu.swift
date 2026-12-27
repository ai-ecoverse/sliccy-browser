import Foundation

// The actions a menu's row takes on the pages the window hosts.

extension CopyLinkUrls {
    /// One link goes to the pasteboard as an address, several as their text.
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { copy() }

    @MainActor func copy() {
        let prepared = copiedLinks
        if prepared.count == 1 {
            BrowserPageLinkClipboard.copy(prepared[0])
        } else {
            BrowserPageLinkClipboard.copy(prepared)
        }
    }
}

extension RefreshHostPageIcon {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) {
        guard case .tabMenuChoice(let choice) = turn.choice else { return }
        turn.context.pullNewIcon(choice.tabID)
    }
}

extension StopHostTabSharing {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.context.stopTabSharing(tabID) }
}

extension ReturnHostTabToSavedAddress {
    @MainActor func perform(on turn: BrowserSidebarMenuTurn) { turn.context.restoreSavedLocation?(tabID) }
}

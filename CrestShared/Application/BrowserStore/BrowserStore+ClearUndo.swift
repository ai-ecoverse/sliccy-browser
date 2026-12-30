import Foundation

extension BrowserStore {
    // MARK: - Actions - Clear Undo

    /// Hands `owner` each offer the core makes this window, while it is open,
    /// to take back open tabs it cleared or archived together.
    func followClears(owner: AnyObject, offered: @escaping @MainActor (OfferClearUndo) -> Void) {
        core.follow(PlatformActionRequested.self, owner: owner) { [weak self] requested in
            guard let self, let windowID = requested.windowID, isOpen(as: windowID),
                case .offerClearUndo(let offer) = requested.action
            else { return }
            offered(offer)
        }
    }

    /// Does what `offer` took back again, which offers its own Undo: runs the
    /// command that cleared, or archives those of its tabs that are still
    /// there, in their Space, which the window then shows. Nothing goes while
    /// the Space is locked.
    func clearAgain(_ offer: OfferClearUndo, accessController: BrowserSpaceAccessController) {
        guard let model = spaceModel(offer.spaceID) else { return }
        let assignment = BrowserSpaceRuntimeAssignment(space: model)
        guard let space = unlockedSpace(matching: assignment, accessController: accessController) else { return }
        guard let again = offer.archivedBy else {
            clearCurrentTabs(matching: assignment, keepingShownTab: offer.keepsShownTab)
            return
        }
        // The core acts on a selection only in a Space the window presents.
        if !presentsSpace(space.id) { selectSpace(space.id) }
        if case .selectionMenuChoice(let choice) = again {
            let tabs = choice.selection.memberTabIDs.map(BrowserSelectionItemID.tab)
            guard let request = BrowserSidebarSelection.capture(tabs, in: space, of: self), !request.ids.isEmpty
            else { return }
            perform(choice.action, for: request)
        } else {
            choose(again, matching: assignment)
        }
    }
}

extension OfferClearUndo {
    /// What Edit › Undo and Redo call it: the title of the menu row or the
    /// command that did it.
    var actionName: String {
        switch archivedBy {
        case .archiveTabsAgainChoice: String(localized: MenuLabel.archiveTabs.text)
        case .selectionMenuChoice(let choice): String(localized: choice.action.label.text)
        default: (keepsShownTab ? BrowserCommand.clearOtherTabs : .clearAllTabs).title()
        }
    }
}

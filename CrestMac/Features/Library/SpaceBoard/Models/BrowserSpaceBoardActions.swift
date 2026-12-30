import SwiftUI

/// What the Space manager does for the window it lies over. Each action
/// names the Space it acts on, which is always the card's own and never
/// simply the one the window shows. What it moves stays where the window is,
/// so the Space manager stays in view; showing a tab or a Space closes it
/// onto what it shows.
@MainActor
struct BrowserSpaceBoardActions {
    // MARK: - Variables

    let model: BrowserRootModel

    private var browser: BrowserStore { model.browser }

    // MARK: - Actions - Showing

    /// Shows the Space, as it last stood, closing the Space manager onto it.
    func showSpace(_ spaceID: UUID) {
        browser.presentSpaceManager(false)
        guard spaceID != browser.selectedSpaceID else { return }
        browser.selectSpace(spaceID)
        guard browser.selectedSpaceID == spaceID else { return }
        model.pages.selectSpace(accessController: model.spaceAccess)
    }

    /// Shows the Space and starts a new tab in it.
    func openNewTab(in spaceID: UUID) {
        showSpace(spaceID)
        guard browser.selectedSpaceID == spaceID else { return }
        model.openNewTab()
    }

    /// Shows the Space with the Library's history of it, closing the Space
    /// manager onto them.
    func showHistory(of spaceID: UUID) {
        showSpace(spaceID)
        guard browser.selectedSpaceID == spaceID else { return }
        model.chrome.presentUtility(.history)
    }

    // MARK: - Actions - Settings

    /// Shows the Space's settings beside its card, where the Space manager
    /// handles them.
    func openSettings(for spaceID: UUID, intent: BrowserSettingsSpaceIntent = .none) {
        guard browser.spaceModel(spaceID) != nil else { return }
        model.spaceManager.edit(spaceID, intent: intent)
    }

    /// Opens a page of a Space's settings beside its card, as Settings opens
    /// one of its own.
    var openSpace: BrowserSettingsOpenSpaceAction {
        BrowserSettingsOpenSpaceAction { [state = model.spaceManager] id, tab, intent in
            state.edit(id, tab: tab, intent: intent)
        }
    }

    /// Adds a Sub-Space after `spaceID`, in its group, and opens its settings
    /// beside its card with its name ready to type, as a new Space opens.
    func addSubSpace(after spaceID: UUID) {
        let browser = browser.profileSettingsBrowser
        do throws(Rejection) {
            try browser.addSubSpace(after: spaceID)
        } catch {
            BrowserNoticeCenter.shared.post(.failure(error.explanation))
            return
        }
        BrowserSpaceGroupUpdateNotice.showIfDue()
        model.spaceManager.edit(browser.selectedSpaceID, tab: .appearance, intent: .newSpace)
    }

    /// Adds a Space, which the window then shows, and opens its settings
    /// beside its card to name it.
    func addSpace() {
        do throws(Rejection) {
            try browser.addSpace()
        } catch {
            BrowserNoticeCenter.shared.post(.failure(error.explanation))
            return
        }
        guard let space = browser.shownSpace else { return }
        model.pages.select()
        openSettings(for: space.id, intent: .newSpace)
    }

    /// Whether the Space can be deleted from its card: never the last one,
    /// nor one already on its way out.
    func canDelete(_ spaceID: UUID) -> Bool {
        browser.spaceModels.count > 1 && !browser.isDeleting(spaceID)
    }

    /// Asks to delete the Space, as the core puts it, before it goes with
    /// its data.
    func deleteSpace(_ spaceID: UUID) {
        guard canDelete(spaceID) else { return }
        requestDeletion(BrowserSpaceDeletionRequest(spaceID: spaceID))
    }

    /// Asks to delete what `request` names, as the core puts it.
    func requestDeletion(_ request: BrowserSpaceDeletionRequest) {
        model.spaceManager.pendingDeletion = request
    }

    // MARK: - Actions - Moving

    /// Does what a card let go of across the Space manager leaves to do, as
    /// the core aimed it: puts the Spaces in the order it left them, asking
    /// first to separate a Sub-Space let go outside its group or to join a
    /// Space let go among a group's cards to that group. Tabs and folders move
    /// with the sidebar's own drag.
    func commit(_ aim: SpaceCardAim) {
        guard aim.moves, let space = browser.spaceModel(aim.carried[0]) else { return }
        // The core orders every Space, those the board leaves out too.
        let order = aim.order + browser.spaceModels.map(\.id).filter { !aim.order.contains($0) }
        let joining = aim.joins.flatMap(browser.spaceModel).flatMap {
            BrowserSpaceGroupChange.joining(space, into: $0, in: browser)
        }
        guard var change = joining ?? (aim.separates ? .separating(space, in: browser) : nil) else {
            browser.orderSpaces(order)
            return
        }
        change.followUp = { $0.orderSpaces(order) }
        model.spaceBoardDrag?.pendingGroupChange = change
    }
}

extension BrowserSpaceBoardActions: BrowserCommandRunner {
    // MARK: - Variables

    /// The window's commands, which a card runs on its own Space. No window
    /// opens from a card, so they are given none to open.
    private var commands: BrowserCommandActions {
        BrowserCommandActions(
            browser: browser, pages: model.pages, chrome: model.chrome, windows: nil, spaceAccess: model.spaceAccess,
            targetWindowID: browser.windowID)
    }

    var context: CommandContext { commands.context }

    // MARK: - Actions - Commands

    /// History shows beside the Space's tabs, so it closes the Space manager
    /// onto them. Everything else happens on the card.
    func perform(_ command: BrowserCommand, inSpace spaceID: UUID) {
        if command == .showHistory {
            showHistory(of: spaceID)
        } else {
            commands.perform(command, inSpace: spaceID)
        }
    }
}

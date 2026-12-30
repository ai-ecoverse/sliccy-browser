import SwiftUI

// MARK: - Types

/// What a Settings page does for the menus of its Spaces: what a chosen row
/// asks for that only the page can show, such as another Space's page or the
/// question a change asks first.
@MainActor
struct BrowserSpaceMenuFollower {
    // MARK: - Variables

    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController
    let rename: (UUID) -> Void
    let editAppearance: (UUID) -> Void
    /// Opens a Sub-Space a row just started, to name it.
    let showAddedSubSpace: (UUID) -> Void
    let requestGroupChange: (BrowserSpaceGroupChange) -> Void
    let requestDeletion: (BrowserSpaceDeletionRequest) -> Void
    var showArtworkCredits: () -> Void = {}

    // MARK: - Actions - Following

    /// Does what the row chosen in the menu of `space` asked for. A row that
    /// starts a Sub-Space asks for its look and its name together, which is
    /// one page here.
    func follow(_ actions: [PlatformAction], from space: SpaceModel) {
        let opened = actions.lazy.compactMap { action -> UUID? in
            if case .openSpaceAppearance(let asked) = action { asked.spaceID } else { nil }
        }.first
        let renamed = actions.lazy.compactMap { action -> UUID? in
            if case .beginSpaceRename(let asked) = action { asked.spaceID } else { nil }
        }.first
        switch (opened, renamed) {
        case (let added?, .some): showAddedSubSpace(added)
        case (let opened?, nil): editAppearance(opened)
        case (nil, let renamed?): rename(renamed)
        case (nil, nil): for action in actions { ask(action, about: space) }
        }
    }

    private func ask(_ action: PlatformAction, about space: SpaceModel) {
        switch action {
        case .confirmJoinSpaceGroup(let asked):
            requestGroupChange(
                BrowserSpaceGroupChange(
                    unlockingSpaceIDs: asked.unlockingSpaceIDs, question: asked.question, formsGroup: true))
        case .confirmSeparateSpace(let asked):
            requestGroupChange(
                BrowserSpaceGroupChange(
                    unlockingSpaceIDs: asked.unlockingSpaceIDs, question: asked.question, formsGroup: false))
        case .confirmDeleteSpace(let asked):
            requestDeletion(BrowserSpaceDeletionRequest(spaceID: asked.spaceID))
        case .confirmDeleteSpaceWithSubSpaces(let asked):
            requestDeletion(BrowserSpaceDeletionRequest(spaceID: asked.spaceID, includesSubSpaces: true))
        case .beginSpaceLockRemoval:
            let assignment = BrowserSpaceRuntimeAssignment(space: space)
            Task { await spaceAccess.updatePolicy(.open, matching: assignment, in: browser) }
        case .showArtworkCredits: showArtworkCredits()
        default: break
        }
    }
}

/// The rows of a menu Settings and the Space manager open for a Space, which
/// the core lays out, a locked Space's too.
struct BrowserSpaceSettingsMenuRows<Question: Query>: View where Question.Answer == MenuAnswer {
    // MARK: - Variables

    let space: SpaceModel
    let follower: BrowserSpaceMenuFollower
    /// The menu to ask for, of the workspace, window and Space it is given.
    let question: (UUID, UUID, UUID) -> Question

    private var browser: BrowserStore { follower.browser }

    /// The core's answer is a value, so the menu observes the session and the
    /// lock it was made from.
    private var rows: [MenuRow] {
        _ = browser.sessionRevision
        _ = follower.spaceAccess.isLocked(space)
        let asked = question(browser.family.workspaceID, browser.windowID, space.id)
        return (try? browser.core.query(asked).rows) ?? []
    }

    // MARK: - Actions - Presentation

    var body: some View {
        CoreMenuRows(
            rows: rows, space: { $0.destinationSpaceID.flatMap { browser.spaceModel($0)?.identity } },
            choose: { choice in
                let assignment = BrowserSpaceRuntimeAssignment(space: space)
                follower.follow(browser.choose(choice, matching: assignment), from: space)
            })
    }
}

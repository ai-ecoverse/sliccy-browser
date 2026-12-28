import Foundation

// MARK: - Types

/// A Space the person asked to delete, and whether its Sub-Spaces go with it.
struct BrowserSpaceDeletionRequest: Identifiable, Equatable {
    let spaceID: UUID
    var includesSubSpaces = false

    var id: UUID { spaceID }
}

/// What the core asks before the Space `request` names is deleted, and how the
/// deletion runs.
@MainActor
struct BrowserSpaceDeletionPlan {
    // MARK: - Variables

    let request: BrowserSpaceDeletionRequest
    let asked: ConfirmDeleteSpace

    // MARK: - Initializers

    /// The plan for `request` in `browser`'s workspace, or nil once the Space
    /// is gone. Reads the Space's group and its names, so a view asks again
    /// when they change.
    init?(_ request: BrowserSpaceDeletionRequest, in browser: BrowserStore) {
        _ = browser.spaceModel(request.spaceID)?.groupMembers.map(\.settings.name)
        let question = SpaceDeletionQuestion(
            workspaceID: browser.family.workspaceID, windowID: browser.windowID, spaceID: request.spaceID,
            includesSubSpaces: request.includesSubSpaces)
        guard let asked = try? browser.core.query(question) else { return nil }
        self.request = request
        self.asked = asked
    }

    // MARK: - Actions - Deleting

    /// Deletes what the plan names through `browser`, handing a primary's
    /// group to `successor` when it goes alone: the whole group's Sub-Spaces
    /// first, then its primary. Throws the rule the core applied or why
    /// erasing failed, keeping what was not deleted yet.
    func run(in browser: BrowserStore, successor: UUID?, dataDeleter: any BrowserSpaceDataDeleting) async throws {
        guard let space = browser.spaceModel(request.spaceID) else { throw BrowserSpaceDeletionError.missingSpace }
        if request.includesSubSpaces {
            for member in space.groupMembers where member !== space {
                try await browser.deleteSpace(member.id, dataDeleter: dataDeleter)
            }
        }
        try await browser.deleteSpace(space.id, newPrimaryID: successor, dataDeleter: dataDeleter)
    }
}

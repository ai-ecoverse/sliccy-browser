import Foundation

/// A change to a Space's group that the person confirms first: making a Space
/// a Sub-Space of another group, or separating a Sub-Space from its group. The
/// core says what the confirmation asks, the Spaces that must be unlocked
/// before it runs, and the change itself.
@MainActor
struct BrowserSpaceGroupChange: Identifiable {
    // MARK: - Variables

    let id = UUID()
    /// The Spaces the device owner unlocks before the change runs.
    let unlockingSpaceIDs: [UUID]
    let question: SettingsConfirmedCommit
    /// Whether the change puts a Space into a group, which builds that predate
    /// Sub-Spaces show on its own.
    let formsGroup: Bool
    /// Runs once the change is applied: a Sub-Space moved out of its group
    /// takes its new place once it is on its own.
    var followUp: (@MainActor (BrowserStore) -> Void)?

    // MARK: - Actions - Asking

    /// Makes `space` a Sub-Space of the group `group` belongs to, which keeps
    /// its session; nil when `space` may not join it.
    static func joining(
        _ space: SpaceModel, into group: SpaceModel, in browser: BrowserStore
    ) -> BrowserSpaceGroupChange? {
        let asked = try? browser.core.query(
            SpaceJoinQuestion(workspaceID: browser.family.workspaceID, spaceID: space.id, groupSpaceID: group.id))
        return asked.map {
            BrowserSpaceGroupChange(
                unlockingSpaceIDs: $0.unlockingSpaceIDs, question: $0.question, formsGroup: true)
        }
    }

    /// Separates the Sub-Space `space` from its group; nil for a Space that is
    /// not a Sub-Space.
    static func separating(_ space: SpaceModel, in browser: BrowserStore) -> BrowserSpaceGroupChange? {
        let asked = try? browser.core.query(
            SpaceSeparationQuestion(workspaceID: browser.family.workspaceID, spaceID: space.id))
        return asked.map {
            BrowserSpaceGroupChange(
                unlockingSpaceIDs: $0.unlockingSpaceIDs, question: $0.question, formsGroup: false)
        }
    }

    // MARK: - Actions - Applying

    /// Applies the change through `browser`'s core. Throws the rule the core
    /// refused it with.
    func apply(in browser: BrowserStore) throws(Rejection) {
        try browser.family.commit(question.intent, from: browser)
        followUp?(browser)
    }
}

import Foundation

/// The groups of this window's workspace, read from the core's read model. A
/// group is a primary and the Sub-Spaces that joined its session, in order:
/// they browse with one profile, the primary keeps the group's history and
/// passwords, and its pinned tabs show in every Sub-Space unless the group
/// keeps them apart. A Space on its own is a group of one.
extension BrowserStore {
    // MARK: - Actions - Reading

    /// The primary of the group `space` belongs to: the Space whose session it
    /// joined, or the Space itself.
    func primary(of space: SpaceModel) -> SpaceModel {
        space.membership?.primaryID.flatMap(spaceModel) ?? space
    }

    /// Whether `space` is a Sub-Space: it joined another Space's session.
    func isSubSpace(_ space: SpaceModel) -> Bool {
        space.membership?.primaryID != nil
    }

    /// The Spaces of this window's workspace grouped as the picker and the
    /// Settings list show them, each group its primary then its Sub-Spaces.
    var spaceGroups: [[SpaceModel]] {
        (workspaceModel?.spaceGroups ?? [])
            .map { $0.members.compactMap { spaceModel($0.spaceID) } }
            .filter { !$0.isEmpty }
    }

    // MARK: - Actions - Changing groups

    /// Adds a Sub-Space right after `spaceID`, which joins that Space's group,
    /// and shows it in this window. Throws the rule that refused it, such as
    /// the Space limit.
    func addSubSpace(after spaceID: UUID) throws(Rejection) {
        try family.commit(
            AddSubSpace(workspaceID: family.workspaceID, windowID: windowID, spaceID: UUID(), fromSpaceID: spaceID),
            from: self)
    }

    /// Moves `spaceID` to where `targetID` stands: before it when it comes
    /// from further on, after it when it comes from earlier. The core keeps
    /// every group together, its primary first.
    func move(_ spaceID: UUID, to targetID: UUID) {
        var order = spaceModels.map(\.id)
        guard let from = order.firstIndex(of: spaceID), let to = order.firstIndex(of: targetID), from != to else {
            return
        }
        order.remove(at: from)
        order.insert(spaceID, at: to)
        orderSpaces(order)
    }

    /// Puts the workspace's Spaces in the order `spaceIDs` lists; the core
    /// keeps every group together.
    func orderSpaces(_ spaceIDs: [UUID]) {
        family.send(
            ReorderSpaces(workspaceID: family.workspaceID, spaceIDs: spaceIDs), from: self)
    }
}

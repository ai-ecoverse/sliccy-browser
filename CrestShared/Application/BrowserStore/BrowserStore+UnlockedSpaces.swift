import Foundation

extension BrowserStore {
    /// Whether the Space `spaceID` names is one of this window's, not being
    /// deleted and unlocked, so a page in it may act for the person.
    func showsUnlockedSpace(_ spaceID: UUID) -> Bool {
        guard !isDeleting(spaceID), let space = spaceModel(spaceID) else { return false }
        return !space.isLocked
    }
}

/// Whether a palette or Start Page still speaks for what the window shows: its
/// source tab must be the one the window shows, in an unlocked Space of the
/// same profile.
extension BrowserStore {
    // MARK: - Actions - Palette Actions

    func isPaletteSourceAvailable(
        _ source: BrowserTabRuntimeAssignment,
        accessController: BrowserSpaceAccessController
    ) -> Bool {
        guard
            let space = selectedUnlockedSpace(
                matching: BrowserSpaceRuntimeAssignment(spaceID: source.spaceID, profileID: source.profileID),
                accessController: accessController)
        else { return false }
        return selectedTabID(in: space.id) == source.tabID && space.shownTab(source.tabID) != nil
    }
}

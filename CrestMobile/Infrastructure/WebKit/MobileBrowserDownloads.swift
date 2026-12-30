import Foundation

/// The download center one browsing mode shares across every window, and the
/// places it chooses for its Spaces' files. The core holds every mode's records;
/// each window shows the records of the profiles it browses.
@MainActor
struct MobileBrowserDownloads {
    // MARK: - Variables

    let center: BrowserDownloadCenter
    let prompts: BrowserDownloadPrompts

    // MARK: - Initializers

    init(
        core: CrestCore,
        workspaceKind: WorkspaceKind = .persistent,
        permissionCenter: BrowserSitePermissionCenter
    ) {
        center = BrowserDownloadCenter(core: core, permissionCenter: permissionCenter)
        // The mode answers for its own Spaces: private windows' for private
        // browsing, every other one's otherwise.
        let isPrivate = workspaceKind.isPrivate
        let space: @MainActor (UUID?) -> SpaceModel? = { [weak core] spaceID in
            guard let spaceID, let core else { return nil }
            return core.state.workspaces.values.lazy.filter { $0.kind.isPrivate == isPrivate }
                .compactMap { $0.spaces.model(spaceID) }.first
        }
        prompts = BrowserDownloadPrompts(core: core, claims: { space($0) != nil })
    }
}

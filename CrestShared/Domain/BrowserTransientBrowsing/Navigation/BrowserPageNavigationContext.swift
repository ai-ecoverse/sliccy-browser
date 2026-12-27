import Foundation

struct BrowserPageNavigationContext: Equatable, Sendable {
    let tabID: UUID
    let title: String
    let customTitle: String?
    let iconMode: TabIconMode
    var spaceAssignment: BrowserSpaceRuntimeAssignment

    var spaceID: UUID { spaceAssignment.spaceID }

    var assignment: BrowserSpaceRuntimeAssignment { spaceAssignment }

    /// The context of `tab` as the core published it, in the Space and
    /// profile its page runs in.
    init(
        tab: TabState,
        spaceID: UUID,
        profileID: UUID
    ) {
        tabID = tab.id
        title = tab.displayTitle
        customTitle = BrowserShownTitle.resolve(tab.customTitle)
        iconMode = tab.iconMode
        spaceAssignment = BrowserSpaceRuntimeAssignment(
            spaceID: spaceID,
            profileID: profileID
        )
    }

    /// A reader-supplied name always wins. Otherwise a resident page's current
    /// document title is more authoritative than the title last persisted for
    /// the tab, including while that page is playing in another Space.
    func mediaSessionOwnerTitle(observedPageTitle: String?) -> String? {
        customTitle
            ?? BrowserShownTitle.resolve(observedPageTitle)
            ?? BrowserShownTitle.resolve(title)
    }
}

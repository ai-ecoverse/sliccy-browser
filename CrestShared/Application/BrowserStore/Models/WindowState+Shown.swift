import Foundation

/// What a window shows, in the identities the browser uses. The core owns it;
/// these only read it.
extension WindowState {
    var shownSpace: UUID { shownSpaceID }

    /// The tab the window shows in a Space, or nil when it shows none there.
    func shownTabID(in spaceID: UUID) -> UUID? {
        shownTabs.first { $0.spaceID == spaceID }?.tabID
    }

}

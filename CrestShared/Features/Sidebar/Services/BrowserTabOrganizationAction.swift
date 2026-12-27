import Foundation

@MainActor
struct BrowserTabOrganizationAction {
    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController

    func canCustomizePinnedIcon(for assignment: BrowserTabRuntimeAssignment) -> Bool {
        liveSpaceAssignment(for: assignment, expectedPlacement: .pinned) != nil
    }

    @discardableResult
    func setPinnedTabEmoji(_ emoji: String, for assignment: BrowserTabRuntimeAssignment) -> Bool {
        guard let space = liveSpaceAssignment(for: assignment, expectedPlacement: .pinned) else { return false }
        return browser.setTabEmojiIcon(emoji, for: assignment.tabID, matching: space)
    }

    @discardableResult
    func clearPinnedTabIcon(for assignment: BrowserTabRuntimeAssignment) -> Bool {
        guard let space = liveSpaceAssignment(for: assignment, expectedPlacement: .pinned) else { return false }
        return browser.clearTabIcon(for: assignment.tabID, matching: space)
    }

    private func liveSpaceAssignment(
        for assignment: BrowserTabRuntimeAssignment,
        expectedPlacement: TabPlacement
    ) -> BrowserSpaceRuntimeAssignment? {
        let spaceAssignment = BrowserSpaceRuntimeAssignment(
            spaceID: assignment.spaceID,
            profileID: assignment.profileID
        )
        guard
            let space = browser.presentedUnlockedSpace(matching: spaceAssignment, accessController: spaceAccess),
            let tab = space.shownTab(assignment.tabID),
            tab.placement == expectedPlacement
        else { return nil }
        return spaceAssignment
    }
}

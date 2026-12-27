import SwiftUI

struct BrowserTabDragSourceModifier: ViewModifier {
    let tab: TabStateModel
    let favicons: FaviconAssets
    let profileID: UUID
    let spaceID: UUID
    var reorder: BrowserSidebarReorderContext?
    var parentSplitGroupID: UUID?
    var isEnabled = true
    var requiresSelectedSpace = false
    /// Whether the tab is the selected one, whose lift stays the sheet of
    /// paper its row is.
    var isTabSelected = false

    @Environment(\.sidebarSpaceIsSelected) private var isSelected

    func body(content: Content) -> some View {
        let isEnabled = SidebarSpaceRole.permitsInteraction(
            isSelected: requiresSelectedSpace ? isSelected : nil, isAvailable: self.isEnabled)
        content
            .modifier(
                BrowserPlatformTabDragSourceModifier(
                    tab: tab,
                    favicons: favicons,
                    profileID: profileID,
                    spaceID: spaceID,
                    reorder: reorder,
                    parentSplitGroupID: parentSplitGroupID,
                    isEnabled: isEnabled,
                    isTabSelected: isTabSelected
                )
            )
    }
}

import SwiftUI

struct BrowserFolderDragSourceModifier: ViewModifier {
    let folder: FolderStateModel
    let profileID: UUID
    let spaceID: UUID
    let reorder: BrowserSidebarReorderContext
    let isEnabled: Bool
    var requiresSelectedSpace = false

    @Environment(\.sidebarSpaceIsSelected) private var isSelected

    func body(content: Content) -> some View {
        let isEnabled = SidebarSpaceRole.permitsInteraction(
            isSelected: requiresSelectedSpace ? isSelected : nil, isAvailable: self.isEnabled)
        content
            .modifier(
                BrowserPlatformFolderDragSourceModifier(
                    folder: folder,
                    profileID: profileID,
                    spaceID: spaceID,
                    reorder: reorder,
                    isEnabled: isEnabled
                )
            )
    }
}

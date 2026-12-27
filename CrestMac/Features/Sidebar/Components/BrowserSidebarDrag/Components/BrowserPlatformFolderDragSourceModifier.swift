import SwiftUI

/// Folders reorder in place among their siblings, on the same path as tabs.
/// See `BrowserSidebarReorderState` for why AppKit's dragging session is not
/// used.
struct BrowserPlatformFolderDragSourceModifier: ViewModifier {
    let folder: FolderStateModel
    let profileID: UUID
    let spaceID: UUID
    let reorder: BrowserSidebarReorderContext
    var isEnabled = true

    func body(content: Content) -> some View {
        content
            .browserSidebarReorderSource(
                item: .folder(BrowserFolderDragItem(folderID: folder.id, spaceID: spaceID, profileID: profileID)),
                section: folder.reorderSection,
                reorder: reorder,
                registersContainer: false,
                isEnabled: isEnabled
            )
    }
}

import SwiftUI

/// The iOS lift for a folder's row. As with tabs, it comes from drag-and-drop
/// so it can coexist with the row's context menu.
struct BrowserPlatformFolderDragSourceModifier: ViewModifier {
    let folder: FolderStateModel
    let profileID: UUID
    let spaceID: UUID
    let reorder: BrowserSidebarReorderContext
    var isEnabled = true

    @Environment(\.colorScheme) private var colorScheme

    private var item: BrowserSidebarReorderItem {
        .folder(BrowserFolderDragItem(folderID: folder.id, spaceID: spaceID, profileID: profileID))
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .browserSidebarReorderSource(
                    item: item,
                    section: folder.reorderSection,
                    reorder: reorder,
                    registersContainer: false
                )
                .browserMobileDraggable {
                    .lifting(item, from: folder.reorderSection, in: reorder)
                } preview: { _ in
                    BrowserFolderDragPreview(
                        folder: folder,
                        favicons: reorder.browser.core.state.favicons,
                        sourceHeight: reorder.state.geometry.frame(
                            ofRow: .folder(folder.id),
                            in: BrowserSpaceRuntimeAssignment(spaceID: spaceID, profileID: profileID)
                        )?.height
                            ?? BrowserFolderDragPreviewLayout.height,
                        rows: reorder.browser.spaceModel(spaceID).map {
                            BrowserFolderDragPreviewRow.resolve(
                                reorder.state.geometry.folderPreviewRows(for: item),
                                in: $0, rootFolderID: folder.id)
                        } ?? [],
                        profileID: profileID
                    )
                    .environment(\.colorScheme, colorScheme)
                }
        } else {
            content
        }
    }
}

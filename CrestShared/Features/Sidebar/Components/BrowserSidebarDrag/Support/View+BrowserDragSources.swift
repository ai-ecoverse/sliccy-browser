import SwiftUI

extension View {
    func browserTabDraggable(
        tab: TabStateModel,
        favicons: FaviconAssets,
        profileID: UUID,
        spaceID: UUID,
        reorder: BrowserSidebarReorderContext? = nil,
        parentSplitGroupID: UUID? = nil,
        isEnabled: Bool = true,
        requiresSelectedSpace: Bool = false,
        isTabSelected: Bool = false
    ) -> some View {
        modifier(
            BrowserTabDragSourceModifier(
                tab: tab,
                favicons: favicons,
                profileID: profileID,
                spaceID: spaceID,
                reorder: reorder,
                parentSplitGroupID: parentSplitGroupID,
                isEnabled: isEnabled,
                requiresSelectedSpace: requiresSelectedSpace,
                isTabSelected: isTabSelected
            )
        )
    }

    /// - Parameters:
    ///   - members: the run behind this row, for platforms that draw their own
    ///     lift preview. macOS lifts the row itself and passes nothing.
    ///   - showsOneRow: whether the split shows as one row, which such a
    ///     preview then draws.
    func browserSplitGroupDraggable(
        item: BrowserSplitGroupDragItem,
        members: [TabStateModel] = [],
        favicons: FaviconAssets? = nil,
        placement: TabPlacement,
        folderID: UUID?,
        reorder: BrowserSidebarReorderContext? = nil,
        showsOneRow: Bool = false,
        isEnabled: Bool = true,
        requiresSelectedSpace: Bool = false
    ) -> some View {
        modifier(
            BrowserSplitGroupDragSourceModifier(
                item: item,
                members: members,
                favicons: favicons,
                placement: placement,
                folderID: folderID,
                reorder: reorder,
                showsOneRow: showsOneRow,
                isEnabled: isEnabled,
                requiresSelectedSpace: requiresSelectedSpace
            )
        )
    }

    func browserFolderDraggable(
        folder: FolderStateModel,
        profileID: UUID,
        spaceID: UUID,
        reorder: BrowserSidebarReorderContext,
        isEnabled: Bool = true,
        requiresSelectedSpace: Bool = false
    ) -> some View {
        modifier(
            BrowserFolderDragSourceModifier(
                folder: folder,
                profileID: profileID,
                spaceID: spaceID,
                reorder: reorder,
                isEnabled: isEnabled,
                requiresSelectedSpace: requiresSelectedSpace
            )
        )
    }

    /// Has a drag that starts in the view carry `picture`, the whole card the
    /// view stands as, in place of a picture of a row. macOS lifts what it
    /// draws and never asks for one.
    func browserDragPicture<Picture: View>(
        @ViewBuilder _ picture: @escaping @MainActor () -> Picture
    ) -> some View {
        environment(\.browserDragCard, BrowserDragCard(picture))
    }
}

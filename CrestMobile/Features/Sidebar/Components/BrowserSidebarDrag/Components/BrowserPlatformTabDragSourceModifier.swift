import SwiftUI

struct BrowserPlatformTabDragSourceModifier: ViewModifier {
    let tab: TabStateModel
    let favicons: FaviconAssets
    let profileID: UUID
    let spaceID: UUID
    var reorder: BrowserSidebarReorderContext?
    var parentSplitGroupID: UUID?
    var isEnabled = true
    /// Whether the tab is the selected one, whose lift stays the sheet of
    /// paper its row is.
    var isTabSelected = false

    @Environment(\.colorScheme) private var colorScheme

    private var item: BrowserTabDragItem {
        BrowserTabDragItem(tabID: tab.id, spaceID: spaceID, profileID: profileID)
    }

    private var section: BrowserSidebarReorderSection {
        .tabs(placement: tab.placement, folderID: tab.folderID)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if let reorder {
            let shape = reorder.state.picture.previewShape ?? .resting(for: tab.placement)
            let parentItemID = parentSplitGroupID.map(BrowserSidebarReorderItemID.splitGroup)
            // The lift comes from drag-and-drop, not a gesture: a row carries a
            // context menu, and UIKit cancels a competing gesture the moment the
            // menu claims the touch. Holding still opens the menu, pulling lifts
            // the row — the pairing the system already arbitrates.
            content
                .browserSidebarReorderSource(
                    item: .tab(item),
                    section: section,
                    reorder: reorder,
                    parentItemID: parentItemID,
                    isEnabled: isEnabled
                )
                .browserMobileDraggable(previewShape: shape, isEnabled: isEnabled) {
                    .lifting(.tab(item), from: section, parentItemID: parentItemID, in: reorder)
                } preview: { sourceWidth in
                    BrowserTabDragPreview(
                        tab: tab,
                        favicons: favicons,
                        profileID: profileID,
                        targetShape: shape,
                        progress: shape == .row ? 0 : 1,
                        rowWidth: tab.placement.isGrid
                            ? BrowserTabDragPreviewLayout.defaultRowWidth : sourceWidth,
                        isSelected: isTabSelected,
                        rowMetrics: .touch
                    )
                    .environment(\.colorScheme, colorScheme)
                }
        } else {
            // A row outside the reorder layout, as in a folder's card, has
            // nowhere to land. It must not fall back to SwiftUI's `onDrag`: a
            // view holds one drag source, so SwiftUI's would replace the
            // router's and, once the card closed, leave none, and UIKit throws
            // when the next drag begins.
            content
        }
    }
}

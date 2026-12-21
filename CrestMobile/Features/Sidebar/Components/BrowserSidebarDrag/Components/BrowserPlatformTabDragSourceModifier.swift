import SwiftUI
import UniformTypeIdentifiers

struct BrowserPlatformTabDragSourceModifier: ViewModifier {
    let tab: TabStateModel
    let favicons: FaviconAssets
    let profileID: UUID
    let spaceID: UUID
    let dragState: BrowserTabDragState
    var reorder: BrowserSidebarReorderContext?
    var parentSplitGroupID: UUID?
    var isEnabled = true
    /// Whether the tab is the selected one, whose lift stays the sheet of
    /// paper its row is.
    var isTabSelected = false

    @State private var sourceSize = CGSize.zero
    @Environment(\.colorScheme) private var colorScheme

    private var item: BrowserTabDragItem {
        BrowserTabDragItem(tabID: tab.id, spaceID: spaceID, profileID: profileID)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if !isEnabled {
            content
        } else if let reorder {
            let shape = reorder.state.liftTargetShape ?? .resting(for: tab.placement)
            // The lift comes from drag-and-drop, not a gesture: a row carries a
            // context menu, and UIKit cancels a competing gesture the moment the
            // menu claims the touch. Holding still opens the menu, pulling lifts
            // the row — the pairing the system already arbitrates.
            content
                .browserSidebarReorderSource(
                    item: .tab(item),
                    section: .tabs(
                        placement: tab.placement,
                        folderID: tab.folderID
                    ),
                    reorder: reorder,
                    parentItemID: parentSplitGroupID.map(BrowserSidebarReorderItemID.splitGroup)
                )
                .browserMobileDraggable(previewShape: shape) {
                    reorder.state.stage(
                        item: .tab(item),
                        section: .tabs(
                            placement: tab.placement,
                            folderID: tab.folderID
                        ),
                        plan: reorder.plan(for: .tab(item))
                    )
                    let payload = (try? JSONEncoder().encode(item)) ?? Data()
                    let provider = NSItemProvider(
                        item: payload as NSData,
                        typeIdentifier: UTType.json.identifier
                    )
                    let token = reorder.state.sessionToken
                    return BrowserMobileDragSession(provider: provider) {
                        guard let token else { return }
                        reorder.state.cancel(session: token)
                    }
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

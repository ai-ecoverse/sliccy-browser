import SwiftUI

/// The iOS lift for a stacked split-group row.
///
/// Identical in shape to the tab row's mobile source, and for the same reason:
/// the row carries a context menu, and `UIContextMenuInteraction` cancels any
/// competing gesture the moment it claims the touch. Drag-and-drop is the one
/// path the system arbitrates against a context menu — holding still opens the
/// menu, pulling lifts the row.
///
/// The provider stages the shared lift, the drop feed supplies positions, and
/// the native source completes cancellation on every supported iOS version.
struct BrowserPlatformSplitGroupDragSourceModifier: ViewModifier {
    let item: BrowserSplitGroupDragItem
    /// The run this row stands for, used only to draw the lift preview.
    let members: [TabStateModel]
    let favicons: FaviconAssets?
    let placement: TabPlacement
    let folderID: UUID?
    let reorder: BrowserSidebarReorderContext
    /// Whether the split shows as one row, whose chevron carries it.
    let showsOneRow: Bool
    var isEnabled = true

    @Environment(\.browserTabCard) private var card

    private var section: BrowserSidebarReorderSection {
        .tabs(placement: placement, folderID: folderID)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            draggableContent(content)
        } else {
            content
        }
    }

    private func draggableContent(_ content: Content) -> some View {
        content
            .browserSidebarReorderSource(
                item: .splitGroup(item),
                section: section,
                reorder: reorder,
                registersContainer: false
            )
            .browserMobileDraggable(liftedFrame: splitFrame) {
                .lifting(.splitGroup(item), from: section, in: reorder)
            } preview: { width in
                if let favicons {
                    BrowserSplitGroupDragPreview(
                        members: members,
                        favicons: favicons,
                        profileID: item.profileID,
                        rowWidth: width,
                        sourceHeight: showsOneRow ? splitFrame()?.height : nil,
                        showsOneRow: showsOneRow
                    )
                }
            }
    }

    /// Where the whole split stands in the window, less the room its row keeps
    /// around its surface, which a card has none of: what a drag of its card,
    /// chevron or header lifts.
    private func splitFrame() -> CGRect? {
        let split = BrowserSidebarReorderItem.splitGroup(item)
        let frame = reorder.state.geometry.frame(ofRow: split.id, in: split.spaceAssignment)
        guard card == nil else { return frame }
        return frame?.insetBy(dx: BrowserSidebarMetrics.layerInset, dy: BrowserSidebarMetrics.containerSpacing)
    }
}

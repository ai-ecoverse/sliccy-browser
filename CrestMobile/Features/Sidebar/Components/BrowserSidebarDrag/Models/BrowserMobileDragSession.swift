import UIKit
import UniformTypeIdentifiers

/// Completion belongs to the native session that captured it, not the row's
/// latest SwiftUI value. UIKit may report both cancellation and session end.
@MainActor
final class BrowserMobileDragSession {
    // MARK: - Variables

    let item: UIDragItem
    /// How many tabs the drag carries together, or one for a row by itself.
    let count: Int
    weak var source: BrowserMobileDragAnchor?
    var previewShape: BrowserTabDragPreviewShape?
    var isDropping = false
    var previewView: UIView?
    var sourceFrame = CGRect.zero
    private var completion: (() -> Void)?

    // MARK: - Initializers

    init(provider: NSItemProvider, count: Int = 1, completion: @escaping () -> Void) {
        item = UIDragItem(itemProvider: provider)
        self.count = count
        self.completion = completion
    }

    // MARK: - Actions - Session

    /// Stages `item`'s lift from `section` and answers the session that
    /// carries it, whose end cancels that lift and never a later one. A row
    /// among those the window has picked lifts them all, and one lifted while
    /// the window picks joins them first. Nil when the core lets nothing go.
    static func lifting(
        _ item: BrowserSidebarReorderItem, from section: BrowserSidebarReorderSection,
        parentItemID: BrowserSidebarReorderItemID? = nil, in reorder: BrowserSidebarReorderContext
    ) -> BrowserMobileDragSession? {
        let selection = reorder.browser.tabMultiSelection
        if selection.isPicking, let row = item.firstSelectionID, !selection.contains(row) {
            BrowserSidebarPicks.begin(with: row, in: reorder.browser)
        }
        guard let (lifted, section, plan) = reorder.lifting(item, from: section, parentItemID: parentItemID)
        else { return nil }
        reorder.state.stage(item: lifted, section: section, plan: plan)
        let payload = (try? JSONEncoder().encode(lifted.dragged)) ?? Data()
        let token = reorder.state.sessionToken
        return BrowserMobileDragSession(
            provider: NSItemProvider(item: payload as NSData, typeIdentifier: UTType.json.identifier),
            count: lifted.carriedCount
        ) {
            guard let token else { return }
            reorder.state.cancel(session: token)
        }
    }

    func finish() {
        let action = completion
        completion = nil
        action?()
    }
}

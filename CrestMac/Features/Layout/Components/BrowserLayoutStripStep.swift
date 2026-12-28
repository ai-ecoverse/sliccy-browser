import SwiftUI

/// Moves a chip of a strip of open tabs aside as far as the core places it
/// while a lift passes or leaves the strip, gliding as the room opens and
/// closes; a band moves its heading this way and reaches over the rest.
struct BrowserLayoutStripStep: ViewModifier {
    // MARK: - Variables

    /// The row whose place the view follows.
    let id: BrowserSidebarReorderItemID

    @Environment(\.browserLayoutStripHolder) private var holder
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Initializers

    /// The chip of `row`.
    init(_ row: SidebarRow) {
        id = BrowserLayoutStripHolder.itemID(of: row)
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let offset = holder?.offset(of: id) ?? .zero
        content
            .offset(offset)
            .animation(CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: offset)
    }
}

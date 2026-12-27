import SwiftUI

/// Makes a line drawn among a strip's chips, such as the one between its
/// saved and open tabs, a mark of the window's shared carry: it measures
/// itself, and moves aside with the chips as far as the core places it.
struct BrowserLayoutStripMark: ViewModifier {
    // MARK: - Variables

    @Environment(\.browserLayoutStripHolder) private var holder
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The mark, as the core names it.
    @State private var key = UUID()

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let holder = holder
        let isActive = holder?.isActive == true
        let offset = isActive ? holder?.state.picture.markShift(of: key) ?? .zero : .zero
        content
            .onGeometryChange(for: CGRect?.self) { proxy in
                isActive ? proxy.frame(in: BrowserSidebarReorderSpace.globalSpace) : nil
            } action: { frame in
                guard let holder else { return }
                guard let frame else {
                    holder.state.geometry.removeMark(key)
                    return
                }
                holder.state.geometry.register(mark: holder.mark(key, at: frame), scrollRegionID: holder.id)
            }
            .onDisappear { holder?.state.geometry.removeMark(key) }
            .offset(offset)
            .animation(CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: offset)
    }
}

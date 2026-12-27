import SwiftUI

/// Registers live bounds for sidebar selection without creating a platform
/// view per row or intercepting input. Inside a scrolling list, frames are
/// measured in content space so scrolling fires zero per-row geometry callbacks.
struct BrowserSidebarSelectionTargetFrame: ViewModifier {
    // MARK: - Variables

    let itemID: BrowserSelectionItemID?
    let browser: BrowserStore?
    let assignment: BrowserSpaceRuntimeAssignment
    let isEnabled: Bool

    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    @Environment(\.browserSidebarScrollRegionID) private var scrollRegionID
    @Environment(\.browserSidebarScrollContentSpace) private var scrollContentSpace
    @Environment(\.browserSidebarDropViewportID) private var sidebarViewportID
    @State private var identity = UUID()

    /// A pointer picks whatever it presses. A finger picks along the scrolling
    /// list alone: a tile outside it measures in the window, and would report
    /// its frame at every step of a Space swipe.
    private var registers: Bool {
        isEnabled && (scrollContentSpace != nil || !capabilities.supportsTouch)
    }

    func body(content: Content) -> some View {
        let itemID = registers ? itemID : nil
        let contentSpace = scrollContentSpace
        let state = sidebarInteraction?.sidebarReorderState
        content
            .onGeometryChange(for: CGRect?.self) { proxy in
                guard itemID != nil, state != nil else { return nil }
                if let contentSpace {
                    return proxy.frame(in: contentSpace)
                }
                return proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
            } action: { frame in
                guard let state else { return }
                guard let itemID, let frame, !frame.isEmpty else {
                    state.geometry.removeSelectionTarget(for: identity)
                    return
                }
                state.geometry.register(
                    selectionTarget: itemID,
                    in: assignment,
                    frame: frame,
                    for: identity,
                    sidebarViewportID: sidebarViewportID,
                    scrollRegionID: scrollRegionID,
                    isContentRelative: contentSpace != nil
                )
            }
            .onDisappear {
                state?.geometry.removeSelectionTarget(for: identity)
            }
    }
}

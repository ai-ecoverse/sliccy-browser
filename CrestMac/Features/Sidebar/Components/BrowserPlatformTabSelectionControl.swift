import SwiftUI

/// Gives the sidebar's selection monitor the close button's visible hit area.
struct BrowserPlatformTabSelectionControl: ViewModifier {
    let assignment: BrowserSpaceRuntimeAssignment
    let isEnabled: Bool

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.browserSidebarScrollRegionID) private var scrollRegionID
    @Environment(\.browserSidebarScrollContentSpace) private var scrollContentSpace
    @Environment(\.browserSidebarDropViewportID) private var sidebarViewportID
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        let state = sidebarInteraction.sidebarReorderState
        let contentSpace = scrollContentSpace
        content
            .onGeometryChange(for: BrowserSidebarReorderGeometry.SelectionControl?.self) {
                [assignment, isEnabled, sidebarViewportID, scrollRegionID] proxy in
                guard isEnabled else { return nil }
                let frame =
                    contentSpace.map { proxy.frame(in: $0) } ?? proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
                guard !frame.isEmpty else { return nil }
                return BrowserSidebarReorderGeometry.SelectionControl(
                    space: assignment, frame: frame, sidebarViewportID: sidebarViewportID,
                    scrollRegionID: scrollRegionID,
                    isContentRelative: contentSpace != nil)
            } action: { control in
                state.geometry.updateSelectionControl(control, for: owner)
            }
            .onDisappear {
                state.geometry.updateSelectionControl(nil, for: owner)
            }
    }
}

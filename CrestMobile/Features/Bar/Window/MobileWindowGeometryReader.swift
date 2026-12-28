import SwiftUI
import UIKit

/// Keeps `geometry` as the window around the view says.
struct MobileWindowGeometryReader: ViewModifier {
    // MARK: - Variables

    let geometry: MobileWindowGeometry

    /// Reads what only one kind of device has: an iPad's windows have buttons
    /// of their own, and a phone turned on its side has its camera at one end.
    @ViewBuilder private var deviceReader: some View {
        if UIDevice.current.userInterfaceIdiom == .phone {
            MobileWindowOrientationReader(geometry: geometry)
        } else {
            // The system measures its buttons against the view that asks, so
            // this one reaches the window's own corner.
            Color.clear
                .onGeometryChange(for: HorizontalEdge?.self) { proxy in
                    Self.buttonsEdge(of: proxy.containerCornerInsets)
                } action: { windowButtonsEdge in
                    geometry.setWindowButtonsEdge(windowButtonsEdge)
                }
                .ignoresSafeArea()
        }
    }

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .background { deviceReader }
            .onInteractiveResizeChange { isResizing in
                geometry.setResizing(isResizing)
            }
    }

    // MARK: - Actions - Reading

    /// The end whose top corner holds the window's buttons. A window without
    /// any still says how round its corners are, alike on both sides, and
    /// buttons reach further in than that, closed or opened.
    private nonisolated static func buttonsEdge(of corners: RectangleCornerInsets) -> HorizontalEdge? {
        // visionOS keeps a window's buttons under it, whatever it says of its
        // corners.
        #if os(visionOS)
            return nil
        #else
            guard corners.topLeading.width != corners.topTrailing.width else { return nil }
            return corners.topLeading.width > corners.topTrailing.width ? .leading : .trailing
        #endif
    }
}

import SwiftUI
import UIKit

/// What the system says of a window that its size alone does not.
@Observable
@MainActor
final class MobileWindowGeometry {
    // MARK: - Variables

    /// Whether the window's edge is being dragged.
    private(set) var isResizing = false
    /// The end of the window's top edge that holds buttons of its own, or nil
    /// for a window without any. The system puts them where its own language
    /// starts, which need not be where Crest's does.
    private(set) var windowButtonsEdge: HorizontalEdge?
    /// Whether a phone on its side has its camera on the left, or nil while
    /// it stands upright.
    private(set) var cameraIsOnLeft: Bool?
    /// How tall the window is, whatever stands over it. In a page's cover the
    /// layout can't say: it leaves out the keyboard and the home indicator.
    private(set) var height: CGFloat = 0

    // MARK: - Actions - Reading

    /// Whether the window's own buttons stand at its right, in a window that
    /// reads in `direction`. Without any, where they would by its reading.
    func windowButtonsAreOnRight(in direction: LayoutDirection) -> Bool {
        (windowButtonsEdge ?? .leading) == (direction == .rightToLeft ? .leading : .trailing)
    }

    /// The room for the window's own buttons in a window that reads in
    /// `direction` with its sidebar on the right, or on the left. They lie over
    /// whatever stands in their corner: a side of the window, a bar, which
    /// starts beside them, or the page, whose own frame is part of the room. A
    /// layout of the window's own, `placement`, keeps its sides clear itself.
    func buttonsRoom(
        sidebarOnRight: Bool, placement: TouchWindowPlacement? = nil, in direction: LayoutDirection
    ) -> MobileWindowButtonsRoom {
        guard windowButtonsEdge != nil else { return .none }
        let areOnRight = windowButtonsAreOnRight(in: direction)
        let height = CGFloat(TouchWindowPlacement.windowButtons.height)
        let lieOverSide = placement?.otherSide.map { ($0.edge == .trailing) == areOnRight } ?? false
        let overPage = placement?.top != nil || lieOverSide ? 0 : height - CrestSpacing.small
        return MobileWindowButtonsRoom(
            overTabList: height, overSidebar: placement == nil && sidebarOnRight == areOnRight ? height : 0,
            overPage: overPage,
            overPageBesideSidebar: sidebarOnRight == areOnRight ? 0 : overPage)
    }

    // MARK: - Mutators

    // The system repeats itself while a window is dragged or turned, so each
    // of these keeps quiet unless what it is told is new.

    func setResizing(_ isResizing: Bool) {
        guard isResizing != self.isResizing else { return }
        self.isResizing = isResizing
    }

    func setWindowButtonsEdge(_ windowButtonsEdge: HorizontalEdge?) {
        guard windowButtonsEdge != self.windowButtonsEdge else { return }
        self.windowButtonsEdge = windowButtonsEdge
    }

    /// Keeps where `orientation` puts a phone's camera. The system names a
    /// phone's sides for the home button, which was opposite the camera.
    func setOrientation(_ orientation: UIInterfaceOrientation) {
        let cameraIsOnLeft = orientation.isLandscape ? orientation == .landscapeRight : nil
        guard cameraIsOnLeft != self.cameraIsOnLeft else { return }
        self.cameraIsOnLeft = cameraIsOnLeft
    }

    func setHeight(_ height: CGFloat) {
        guard height != self.height else { return }
        self.height = height
    }
}

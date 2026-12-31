import SwiftUI

/// The size a window's layout goes by: the window's own, held while its edge
/// is dragged, so the layout changes once.
///
/// The system also resizes a window nobody sees, to picture it for the app
/// switcher, and can say an edge is dragged as the window leaves or comes back.
/// Neither is a size to lay out for, or a reason to keep an old one.
struct MobileSettledWindowSize: Equatable {
    // MARK: - Variables

    /// The size, or nil until the window has said one.
    private(set) var size: CGSize?

    // MARK: - Actions - Reading

    /// How the window is laid out. One that has yet to say its size is taken
    /// for the kind its device mostly has, not for one with no room.
    func presentation(isPhone: Bool) -> MobileBrowserPresentation {
        guard let size else { return isPhone ? .compact : .regular }
        return .fitting(size, isPhone: isPhone)
    }

    // MARK: - Mutators

    /// Takes `available`, the size the window has now, unless it is held.
    /// Returns whether the size changed.
    mutating func settle(at available: CGSize, isResizing: Bool, scenePhase: ScenePhase) -> Bool {
        guard available.width > 0, available.height > 0, available != size else { return false }
        if size != nil {
            guard scenePhase != .background, !(isResizing && scenePhase == .active) else { return false }
        }
        size = available
        return true
    }
}

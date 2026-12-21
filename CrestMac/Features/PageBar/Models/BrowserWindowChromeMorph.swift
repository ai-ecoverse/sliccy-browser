import SwiftUI

/// The window chrome that moves between the sidebar and the top of the page
/// as the address bar changes place.
///
/// Each place's chrome leaves and arrives on a ``BrowserChromeMorphStage``,
/// travelling a short way toward the other place as it fades, so Core
/// Animation plays the move and SwiftUI lays out nothing while it does.
enum BrowserWindowChromeMorph: Hashable, Sendable {
    /// Back, forward and reload.
    case navigation
    /// The address field.
    case addressField

    // MARK: - Static Variables

    /// How far the top address bar travels toward the sidebar's edge as it
    /// leaves, and arrives from.
    static func topBarTravel(fromLeading: Bool) -> CGPoint {
        CGPoint(x: fromLeading ? -32 : 32, y: 8)
    }

    /// How far the sidebar's navigation and address strip travel toward the
    /// top of the page as they leave, and arrive from.
    static func sidebarTravel(towardTrailing: Bool) -> CGPoint {
        CGPoint(x: towardTrailing ? 28 : -28, y: -10)
    }
}

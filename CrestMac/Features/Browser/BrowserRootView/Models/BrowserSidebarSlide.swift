import SwiftUI

/// The sidebar's slides at the length the person chose in Appearance.
///
/// Every sidebar motion keeps its own curve and its length beside the others:
/// the choice is the length of the slide out over the page, and every other
/// slide — retreating, hiding, docking — stretches or shortens by the same
/// factor. A length of zero puts the sidebar in place at once, as Reduce
/// Motion does. The length itself, in milliseconds, is
/// ``BrowserDeviceAppearanceStore/sidebarSlideLength``.
struct BrowserSidebarSlide: Equatable, Sendable {
    // MARK: - Static Variables

    /// The length, in milliseconds, of the slide out over the page that the
    /// sidebar's motions are drawn at, and that every chosen length is
    /// measured against.
    static let standardLength = CrestMotion.floatingPaneTransition * 1000

    /// The slide the person chose.
    @MainActor static var chosen: BrowserSidebarSlide {
        BrowserSidebarSlide(milliseconds: BrowserDeviceAppearanceStore.shared.sidebarSlideLength)
    }

    // MARK: - Variables

    /// How each slide's length compares with its standard one; zero snaps.
    let scale: Double

    /// Whether the sidebar goes into place at once.
    var snaps: Bool { scale == 0 }

    // MARK: - Initializers

    /// The slide that takes `milliseconds`, held to the lengths the core
    /// allows, to come out over the page. A stale or hand-edited length never
    /// stalls the sidebar or runs it backwards.
    init(milliseconds: Double) {
        scale = AppearanceNumber.sidebarSlideLength.bounded(milliseconds) / Self.standardLength
    }

    // MARK: - Actions - Motion

    /// `motion`, one of the sidebar's own, at this slide's length, or nil
    /// where the sidebar snaps.
    func animation(_ motion: Animation) -> Animation? {
        snaps ? nil : motion.speed(1 / scale)
    }

    /// How long a phase that waits out `length` of standard motion waits at
    /// this slide's length.
    func delay(_ length: Duration) -> Duration {
        length * scale
    }
}

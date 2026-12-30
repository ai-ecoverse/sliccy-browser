import Foundation

/// How fast the Space manager comes and goes: the share of its full length
/// the person chose, or the system's fade where motion is reduced. The
/// window's crossfade into the Space manager, and the window's view shrinking
/// under it, keep the pace the cards slide in at.
struct BrowserSpaceManagerPace: Equatable {
    // MARK: - Variables

    /// The share of its full length the cards' slide takes, from 0, where
    /// they lie in place from the start, to 1.
    let length: Double
    let reducesMotion: Bool

    /// Whether the cards lie in place from the start, with no slide.
    var isInstant: Bool { !reducesMotion && length <= 0 }

    /// The pace the person chose, as the device's appearance keeps it.
    @MainActor
    static func chosen(reducesMotion: Bool) -> BrowserSpaceManagerPace {
        BrowserSpaceManagerPace(
            length: BrowserDeviceAppearanceStore.shared.spaceManagerOpenLength, reducesMotion: reducesMotion)
    }
}

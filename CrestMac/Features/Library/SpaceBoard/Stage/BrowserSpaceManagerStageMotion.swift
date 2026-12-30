import SwiftUI

/// The springs the Space manager's stage moves its pieces on: the crossfade
/// and the cards' deal at the pace the person chose, and the board's own
/// motions, each the spring of the motion SwiftUI would play there. Where
/// motion is reduced each of them is only the fade it keeps, and nothing
/// travels.
struct BrowserSpaceManagerStageMotion {
    // MARK: - Variables

    let pace: BrowserSpaceManagerPace

    /// Whether the cards fade where they lie, or stand in a new place at
    /// once, rather than slide.
    var fades: Bool { pace.reducesMotion }

    /// The crossfade between the window and the Space manager, which the
    /// cards slide out on as it goes, or nil where it comes and goes at once.
    var crossfade: Spring? { paced(CrestMotion.spaceManagerCrossfadeSpring) }

    /// The cards' slide in from the board's trailing edge, or nil where they
    /// lie in place from the start.
    var deal: Spring? { paced(CrestMotion.spaceBoardDealSpring) }

    /// A Space's card moving to the board's first place for its settings as
    /// the others drop away, and back.
    var focus: Spring { unlessFading(CrestMotion.spaceManagerFocusSpring) }

    /// A Space's settings fading from beside its card.
    var gather: Spring { .smooth(duration: CrestMotion.spaceManagerGatherTransition) }

    /// The cards making room for one carried along the board, and one let go
    /// settling into its place.
    var collection: Spring { unlessFading(CrestMotion.collectionSpring) }

    // MARK: - Actions - Timing

    /// How long the card at `index` waits before it slides in, after the
    /// card before it: none where the cards fade.
    func dealDelay(forCardAt index: Int) -> TimeInterval {
        guard !fades, pace.length > 0 else { return 0 }
        return Double(min(index, 8)) * CrestMotion.spaceBoardDealStagger * min(1, pace.length)
    }

    /// How long a card waits before it drops away below the board for the
    /// settings of the card `distance` places from it: the nearer ones first,
    /// or none where the cards fade.
    func fallDelay(atDistance distance: Int) -> TimeInterval {
        fades ? 0 : Double(max(0, distance - 1)) * CrestMotion.spaceBoardDealStagger
    }

    /// `spring` for a piece that changes place or size, or nil where it takes
    /// its new one at once.
    func travel(_ spring: Spring?) -> Spring? {
        fades ? nil : spring
    }

    /// `spring`, or the fade where motion is reduced.
    private func unlessFading(_ spring: Spring) -> Spring {
        fades ? .smooth(duration: CrestMotion.reducedMotionFadeTransition) : spring
    }

    /// `spring` at the person's pace: the fade where motion is reduced, and
    /// none where the Space manager comes and goes at once.
    private func paced(_ spring: Spring) -> Spring? {
        if fades { return unlessFading(spring) }
        guard pace.length > 0 else { return nil }
        return pace.length >= 1 ? spring : Spring(duration: spring.duration * pace.length, bounce: spring.bounce)
    }
}

import SwiftUI

/// The ground a transient overlay's card floats on, as the surface would
/// draw it.
struct BrowserTransientStageScrim {
    let opacity: Double
    let allowsDismissal: Bool
    /// The part of the surface the ground leaves undimmed along each edge.
    let insets: EdgeInsets
    /// The corner radius of the page the ground dims, which a shell's own
    /// stage rounds the ground to.
    let cornerRadius: CGFloat
    /// Whether the ground fades to each opacity it is given on its own curve,
    /// as the card grows, instead of taking the opacity at once.
    let fadesIn: Bool
    let reduceMotion: Bool
    let dismiss: () -> Void
}

/// The motion of a transient overlay's card and its controls, posed as
/// ``BrowserTransientMotion`` poses it.
struct BrowserTransientStageMotion {
    let state: BrowserPeekMotionState?
    /// The size of the surface the card moves across.
    let containerSize: CGSize
    let reduceMotion: Bool
    let pace: BrowserPeekPace
}

/// A part of a card on a shell's stage that takes presses: the stage lets
/// presses anywhere else around the card through to the scrim.
enum BrowserTransientStagePart: Hashable {
    case controls
    case card

    // MARK: - Static Variables

    /// The space the card's parts tell the stage where they stand in: the
    /// card and its controls as the stage lays them out.
    static var spaceName: String { "crest-transient-stage-card" }
}

/// What plays a transient overlay's scrim fade and its card's motion.
///
/// The surface hands its stage the scrim and the card with its controls and
/// lays out nothing differently. ``BrowserTransientSwiftUIStage`` animates
/// both with SwiftUI. A shell's own stage draws the scrim where SwiftUI would
/// and carries the card along its motion from where SwiftUI rests it, on its
/// own clock, so SwiftUI draws nothing while either moves.
@MainActor
protocol BrowserTransientStage {
    associatedtype Scrim: View
    associatedtype Card: ViewModifier

    /// The scrim, laid over the whole surface.
    func scrim(_ scrim: BrowserTransientStageScrim) -> Scrim
    /// Carries the card and its controls, laid out as given, along `motion`.
    func card(_ motion: BrowserTransientStageMotion) -> Card
}

extension EnvironmentValues {
    /// Told where a part of a card on the shell's stage that takes presses
    /// stands, in ``BrowserTransientStagePart/spaceName``, whenever it moves.
    /// Nil off a stage.
    @Entry var browserTransientStagePart: (@MainActor (BrowserTransientStagePart, CGRect) -> Void)? = nil
}

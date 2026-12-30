import SwiftUI

/// A Peek's own stage, which plays the scrim's fade and the card's motion
/// with Core Animation instead of SwiftUI, so neither waits on the app's
/// frame clock and nothing in the card is drawn again while it moves.
///
/// The card's spring is posed across the surface the scrim covers, so the
/// card finds where it stands on that surface through the scrim's view.
@MainActor
final class BrowserPeekStage: BrowserTransientStage {
    // MARK: - Types

    /// Carries the card and its controls along their motion on the stage.
    struct CardMotion: ViewModifier {
        let stage: BrowserPeekStage
        let motion: BrowserTransientStageMotion

        func body(content: Content) -> some View {
            BrowserPeekCard(stage: stage, content: content, motion: motion)
        }
    }

    // MARK: - Variables

    /// The scrim's view, which covers the whole surface the card moves
    /// across.
    weak var ground: BrowserPeekGroundView? {
        didSet { replayCard() }
    }
    /// Plays the card's motion again from where the card now stands on the
    /// ground.
    var replayCard: @MainActor () -> Void = {}

    // MARK: - Actions - Staging

    func scrim(_ scrim: BrowserTransientStageScrim) -> BrowserPeekGround {
        BrowserPeekGround(stage: self, scrim: scrim)
    }

    func card(_ motion: BrowserTransientStageMotion) -> CardMotion {
        CardMotion(stage: self, motion: motion)
    }
}

import SwiftUI

/// The stage SwiftUI plays itself, for a shell without a stage of its own:
/// the scrim fades and the card springs on SwiftUI's own clock.
struct BrowserTransientSwiftUIStage: BrowserTransientStage {
    func scrim(_ scrim: BrowserTransientStageScrim) -> BrowserTransientScrim {
        BrowserTransientScrim(
            opacity: scrim.opacity,
            allowsDismissal: scrim.allowsDismissal,
            insets: scrim.insets,
            fadesIn: scrim.fadesIn,
            dismiss: scrim.dismiss
        )
    }

    func card(_ motion: BrowserTransientStageMotion) -> BrowserTransientMotionTransform {
        BrowserTransientMotionTransform(motion: motion)
    }
}

import SwiftUI

/// Fades what comes or goes for only part of the way a tab group takes to open
/// or close, such as its card, which is gone by the time its pictures have
/// left it.
struct BrowserOpenGroupFade: ViewModifier, Animatable {
    // MARK: - Variables

    /// How far the group has opened, from 0 as its card to 1 as its panel.
    nonisolated var progress: CGFloat
    /// How far it has opened where the content is out of sight.
    let hidden: CGFloat
    /// How far it has opened where all of the content shows.
    let shown: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.opacity(min(max((progress - hidden) / (shown - hidden), 0), 1))
    }
}

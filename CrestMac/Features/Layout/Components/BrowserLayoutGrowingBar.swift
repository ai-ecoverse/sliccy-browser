import SwiftUI

/// Brings the bar along the window's top down into place as the window's
/// border grows over the page: its pieces, the page's edge and the window's
/// own buttons move on the same frames, so the bar comes to look as one that
/// always shows. The page itself keeps its place and size.
struct BrowserLayoutGrowingBar: ViewModifier, Animatable {
    // MARK: - Variables

    /// How much of the bar is out: none of it at 0, all of it at 1.
    nonisolated var share: CGFloat
    /// How deep all of it stands, with any room the system covers over it.
    nonisolated var depth: CGFloat
    let model: BrowserRootModel
    let ground: BrowserLayoutGrownBorder.Ground
    /// The window's buttons, where the bar holds them.
    let windowControls: BrowserWindowControlsAnchor?

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(share, depth) }
        set { (share, depth) = (newValue.first, newValue.second) }
    }

    private var isAway: Bool { share <= 0 }
    /// How far above its place the bar stands.
    private var rise: CGFloat { (1 - share) * depth }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .offset(y: -rise)
            .background(alignment: .top) {
                BrowserLayoutGrownBorder(share: share, depth: depth, model: model, ground: ground)
            }
            .opacity(isAway ? 0 : 1)
            // Shown from its first frame to its last, rather than faded.
            .animation(nil, value: isAway)
            .onChange(of: rise, initial: true) { _, rise in
                windowControls?.raise(by: rise, tucked: isAway)
            }
            .onDisappear { windowControls?.raise(by: 0, tucked: false) }
    }
}

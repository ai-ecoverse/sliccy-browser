import SwiftUI

/// Keeps a side or bar off its edge of the window until its
/// ``BrowserLayoutEdgeReveal`` brings it out over the page, on the shown
/// Space's colours.
struct BrowserLayoutHidingSurface: ViewModifier {
    // MARK: - Variables

    let reveal: BrowserLayoutEdgeReveal
    let edge: LayoutEdge
    /// How deep the surface stands in from its edge.
    let depth: CGFloat
    let space: SpaceModel?
    let spaces: [SpaceModel]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let isRevealed = reveal.isRevealed
        content
            .background { BrowserRootBackdrop(space: space, spaces: spaces).crestElevation(.panel) }
            .overlay {
                // A hidden surface tracks nothing; a shown one holds while
                // the pointer is on it, as the sidebar's card does.
                if isRevealed {
                    BrowserSurfaceHoverTracker(
                        isRevealedByPointer: reveal.isRevealedByPointer, hidingEdge: edge.edge,
                        revealHold: .seconds(CrestMotion.chromeTransition), onHoverChange: reveal.hold
                    )
                    .accessibilityHidden(true)
                }
            }
            .offset(isRevealed ? .zero : edge.inward(-depth))
            .opacity(isRevealed ? 1 : 0)
            .allowsHitTesting(isRevealed)
            .accessibilityHidden(!isRevealed)
            .animation(CrestMotion.chrome.unlessReducingMotion(reduceMotion), value: isRevealed)
            .onDisappear(perform: reveal.end)
    }
}

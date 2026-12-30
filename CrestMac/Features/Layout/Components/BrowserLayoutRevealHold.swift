import SwiftUI

/// Lets a side or bar that hides off its edge of the window take the pointer
/// while it is out, which holds it there as it does the sidebar's card. A
/// hidden one tracks nothing and takes no press.
struct BrowserLayoutRevealHold: ViewModifier {
    // MARK: - Variables

    let reveal: BrowserLayoutEdgeReveal
    let edge: LayoutEdge

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let isRevealed = reveal.isRevealed
        content
            .overlay {
                if isRevealed {
                    BrowserSurfaceHoverTracker(
                        isRevealedByPointer: reveal.isRevealedByPointer, hidingEdge: edge.edge,
                        revealHold: .seconds(CrestMotion.chromeTransition), onHoverChange: reveal.hold
                    )
                    .accessibilityHidden(true)
                }
            }
            .allowsHitTesting(isRevealed)
            .accessibilityHidden(!isRevealed)
            .onDisappear(perform: reveal.end)
    }
}

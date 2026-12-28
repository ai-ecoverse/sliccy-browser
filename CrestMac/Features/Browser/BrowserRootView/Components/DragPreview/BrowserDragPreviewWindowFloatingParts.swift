import SwiftUI

/// The parts a carried tab floats out of a row too short for them, in the
/// preview window over the lift's own art, so the part the pointer is over
/// always shows: they stand still in the window's coordinates while the art
/// follows the pointer, so the host keeps them in a layer of their own that
/// never moves with it.
///
/// The cluster grows out of its row from `CrestMotion.entranceScale` as it
/// fades in, and goes back into it the same way; with less motion it only
/// fades.
///
/// The core stands the cluster from the window's left edge, so it is placed
/// left to right in every language and gets the ambient direction back.
struct BrowserDragPreviewWindowFloatingParts: View {
    // MARK: - Variables

    let presentation: BrowserDragPreviewWindowPresentation

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        let canvas = presentation.canvasFrame
        let reducesMotion = presentation.reducesMotion
        ZStack(alignment: .topLeading) {
            Color.clear
            if let highlight = presentation.floatingParts, let floating = highlight.floating {
                BrowserSidebarTabDropCluster(highlight: highlight, floating: floating, reduceMotion: reducesMotion)
                    .environment(\.layoutDirection, layoutDirection)
                    .offset(x: floating.frame.minX, y: floating.frame.minY)
                    // As big as the canvas, so the cluster grows out of the
                    // point of it nearest its row, in the canvas's terms.
                    .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
                    .transition(transition(from: floating.origin, in: canvas.size, reducesMotion: reducesMotion))
                    .id(highlight.rowID)
            }
        }
        .animation(
            reducesMotion ? CrestMotion.reducedMotionFade : CrestMotion.floatingPane,
            value: presentation.floatingParts?.rowID
        )
        .frame(width: canvas.width, height: canvas.height)
        .offset(x: canvas.minX, y: canvas.minY)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Actions - Motion

    /// How the cluster comes and goes: growing out of `origin` in a canvas
    /// `size` big as it fades, or only fading where motion is reduced.
    private func transition(from origin: CGPoint, in size: CGSize, reducesMotion: Bool) -> AnyTransition {
        guard !reducesMotion, size.width > 0, size.height > 0 else { return .opacity }
        let anchor = UnitPoint(x: origin.x / size.width, y: origin.y / size.height)
        return .scale(scale: CrestMotion.entranceScale, anchor: anchor).combined(with: .opacity)
    }
}

import SwiftUI

/// One Space's page of a piece that pages with a Space swipe: across a bar
/// or down a rail, each Space in the swipe's view stands a step from the
/// next, and the pages slide through the piece on the swipe's fraction, the
/// way the swipe goes. A page that comes into view as a slide sets off
/// starts a step away on its own side, so it slides in rather than fading
/// in place. Where motion is reduced the pages cross-fade on the same
/// fraction instead.
struct BrowserLayoutSpacePage: ViewModifier {
    // MARK: - Variables

    /// The two Spaces a swipe has in view and how far it has gone, or nil
    /// at rest.
    let sample: BrowserLayoutSpaceSwipe.Sample?
    /// The Space whose page this is.
    let spaceID: UUID
    /// How far one Space's page stands from the next's.
    let step: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let direction: CGFloat = layoutDirection == .leftToRight ? 1 : -1
        let slides = sample != nil && !reduceMotion
        let side: CGFloat = sample?.leadingID == spaceID && sample?.trailingID != spaceID ? -1 : 1
        content
            .offset(x: slides ? (sample?.offset(of: spaceID, step: step) ?? 0) * direction : 0)
            .opacity(reduceMotion ? sample?.opacity(of: spaceID) ?? 1 : 1)
            .transition(
                .asymmetric(
                    insertion: slides ? .offset(x: side * step * direction) : .opacity,
                    removal: .identity
                )
            )
    }
}

import SwiftUI

/// A layout's pinned extensions across a bar or a row, or down a rail: the
/// shown Space's, and while a Space swipe moves, those of each Space it has
/// in view, paging with their Space as its pinned tabs do.
///
/// At rest the shown Space's measure themselves, and stay in place with
/// none pinned, so the Space's profile is ready for them. While a swipe
/// moves, the line eases from the length of the one Space's to the other's,
/// so the room beside them gives and takes as it goes.
struct BrowserLayoutExtensionPages<Pins: View>: View {
    // MARK: - Variables

    /// What the piece draws from, whose Space or swipe it follows.
    let pieces: BrowserLayoutPieceContext
    let form: BrowserLayoutPieceForm
    /// How far a Space's pins reach along the line.
    let reach: (SpaceModel) -> CGFloat
    /// A Space's pins.
    @ViewBuilder let pins: (SpaceModel) -> Pins

    @Environment(\.browserLayoutGrid) private var grid
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Presentation

    var body: some View {
        let browser = pieces.model.browser
        let swipe = pieces.swipe
        let length = swipe?.eased(in: browser, reach)
        // Across, each Space's stand at their own length, the one a gap after
        // the other; down a rail, a rail's width apart.
        let step =
            form.isAcross
            ? (swipe?.sample.flatMap { browser.spaceModel($0.leadingID) }.map(reach) ?? 0) + grid.gap
            : BrowserLayoutPlan.unit
        BrowserLayoutSpacePages(browser: browser, space: pieces.space, swipe: swipe, step: step) { space, _ in
            // Across, each page keeps its own length whatever the line's;
            // down a rail the pins wrap at its width.
            pins(space).fixedSize(horizontal: form.isAcross, vertical: false)
        }
        .frame(width: form.isAcross ? length : nil, height: form.isAcross ? nil : length, alignment: .topLeading)
        .modifier(
            BrowserLayoutSpacePageEnds(travel: swipe?.travel ?? 0, softens: !reduceMotion && swipe?.sample != nil))
    }
}

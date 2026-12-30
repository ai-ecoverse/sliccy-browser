import SwiftUI

/// A piece's page for each Space a swipe has in view, sliding through the
/// piece as the swipe goes, the way the sidebar's own pages do, or the page
/// of one Space alone where the piece follows no swipe. Only the shown
/// Space's page takes the pointer.
struct BrowserLayoutSpacePages<Page: View>: View {
    // MARK: - Variables

    let browser: BrowserStore
    /// The Space the piece shows where it follows no swipe.
    let space: SpaceModel?
    /// The swipe the pages follow, or nil where they stand still.
    let swipe: BrowserLayoutSpaceSwipe?
    /// Whether each page wears its own Space's ink, so the one a swipe leaves
    /// keeps it as it goes.
    var inks = true
    /// How far one Space's page stands from the next's.
    let step: CGFloat
    /// A Space's page, and whether it is the shown Space's.
    @ViewBuilder let page: (SpaceModel, Bool) -> Page

    // MARK: - Actions - Presentation

    var body: some View {
        let sample = swipe?.sample
        let shownID = browser.shownSpace?.id
        let spaceIDs = swipe?.spaceIDs(shownID: shownID) ?? space.map { [$0.id] } ?? []
        ZStack(alignment: .topLeading) {
            ForEach(spaceIDs, id: \.self) { spaceID in
                if let space = browser.spaceModel(spaceID) {
                    Group {
                        if inks {
                            page(space, spaceID == shownID)
                                .modifier(SpaceColorScheme(space: space))
                        } else {
                            page(space, spaceID == shownID)
                        }
                    }
                    .modifier(BrowserLayoutSpacePage(sample: sample, spaceID: spaceID, step: step))
                    .allowsHitTesting(spaceID == shownID)
                    .accessibilityHidden(spaceID != shownID)
                }
            }
        }
        // A settling slide moves the pages on its own curve, wherever the
        // piece stands.
        .animation(swipe?.settleAnimation, value: sample)
    }
}

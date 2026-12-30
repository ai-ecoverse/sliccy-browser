import SwiftUI

/// The bar of a phone on its side: the same buttons in a column beside the
/// page, and under them the one that puts them away. A finger that goes from
/// the column toward the page brings the tabs out after it.
struct MobileSideColumn: View {
    // MARK: - Variables

    let side: MobileSideWindow
    let context: MobileBarContext
    /// Whether a Start Page shows, whose field is its address, so the column
    /// keeps only the way to the tabs.
    let isOnStartPage: Bool
    let address: String
    let openPalette: () -> Void
    /// Moves to the tab before or after the shown one, for VoiceOver.
    let stepTab: (AdjacentDirection) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        let edge = side.form.edge(in: layoutDirection)
        let areAway = side.buttonsAreAway
        VStack(spacing: MobileSideLayout.plateSpacing) {
            buttons
                .offset(x: areAway && !reduceMotion ? edge.outward(MobileSideLayout.buttonTravel) : 0)
                .opacity(areAway ? 0 : 1)
                .allowsHitTesting(!areAway)
                .accessibilityHidden(areAway)
            if !isOnStartPage {
                toggle(areAway: areAway)
            }
        }
        .animation(reduceMotion ? CrestMotion.reducedMotionFade : CrestMotion.toolbar, value: areAway)
        .font(.system(size: MobileBrowserChromeLayout.compactToolbarSymbolSize, weight: .semibold))
        .padding(edge.edges, MobileSideLayout.columnInset)
        .padding(edge.opposite.edges, MobileSideLayout.pageGap)
        .frame(height: side.form.displayHeight)
        .background {
            // The whole strip takes the swipe, unless the page has it.
            if !(areAway && side.form.makesStrip) {
                Color.clear.contentShape(.rect)
            }
        }
        .simultaneousGesture(tabsSwipe)
        // The column hangs from the display's top, so it keeps its place while
        // the keyboard takes room at the bottom. Without a least height this
        // would grow as tall as the column and be centered in what is left.
        .frame(
            maxWidth: .infinity, minHeight: 0, maxHeight: .infinity,
            alignment: edge == .leading ? .topLeading : .topTrailing
        )
        .ignoresSafeArea()
    }

    // MARK: - Actions - Drawing

    private var buttons: some View {
        CrestGlassGroup(spacing: 0) {
            VStack(spacing: MobileSideLayout.plateSpacing) {
                if isOnStartPage {
                    plate([.tabs])
                } else {
                    plate(context.fitted.before)
                    MobileSideSitePlate(
                        context: context, address: address, openPalette: openPalette, stepTab: stepTab)
                    plate(context.fitted.after)
                }
            }
        }
    }

    @ViewBuilder
    private func plate(_ pieces: [BarPiece]) -> some View {
        if !pieces.isEmpty {
            MobileSidePlate {
                ForEach(pieces, id: \.self) { piece in
                    MobileBarPieceView(piece: piece, context: context, place: .column)
                        .accessibilityLabel("Close Tabs", isEnabled: piece == .tabs && side.tabsAreOpen)
                }
            }
        }
    }

    /// Puts the buttons away and brings them back, pointing the way they go.
    private func toggle(areAway: Bool) -> some View {
        CrestGlassGroup(spacing: 0) {
            MobileSidePlate {
                Button(
                    areAway ? "Show Buttons" : "Hide Buttons",
                    systemImage: areAway == side.form.isOnRight ? "chevron.left" : "chevron.right",
                    action: side.toggleButtons
                )
                .labelStyle(.iconOnly)
                .buttonStyle(CrestGlassButtonStyle(wearsGlass: false))
            }
        }
    }

    // MARK: - Actions - Swiping

    /// Brings the tabs out toward the page, or puts them back.
    private var tabsSwipe: some Gesture {
        DragGesture(minimumDistance: MobileTabSwipe.recognitionDistance)
            .onChanged { value in
                let distance = side.form.distanceTowardPage(value.translation)
                guard abs(distance) > MobileSideLayout.swipeDistance, abs(distance) > abs(value.translation.height),
                    (distance > 0) != side.tabsAreOpen
                else { return }
                context.run(context.showTabViewer)
            }
    }
}

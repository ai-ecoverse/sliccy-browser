import SwiftUI

/// A phone's bar over its page: the address, and the buttons the bar's layout
/// stands either side of it.
struct MobileCompactPageToolbar: View {
    // MARK: - Variables

    let browser: BrowserStore
    let pageActions: MobileSelectedPageActionPort?
    /// The bar's buttons and what they act on, or nil where the address stands
    /// alone.
    let context: MobileBarContext?
    /// Whether the bar has shrunk to the site's name.
    let isShrunk: Bool
    /// The end of the bar where the window's own buttons stand beside it, or
    /// nil where none do.
    var windowButtonsEdge: HorizontalEdge?
    @Binding var address: String
    @Binding var isAddressEditing: Bool
    let submitAddress: () -> Void
    let beginNewTab: () -> Void
    let showToolbar: () -> Void
    /// The swipe through the shown Space's tabs this bar drives.
    let tabSwipe: MobileTabSwipe
    /// The bar may swipe through the shown Space's tabs and show its split's
    /// cards: false while the Space is locked, whose tabs it must not show.
    let canSwipeTabs: Bool
    /// The tabs a swipe reaches either side, as the core answers it.
    let swipeNeighbors: () -> SwipeNeighborTabs
    /// Shows the tab a swipe landed on.
    let showSwipedTab: (UUID) -> Void
    /// The drag on the address that brings the tab viewer up.
    let transition: MobileCompactChromeTransition
    let compactTransitionEnded: (CGSize) -> Void
    /// Opens the command palette over the address bar.
    var openPalette: (() -> Void)?
    var isPaletteShown = false
    /// The namespace in which the palette grows out of the address bar.
    var commandSurfaceNamespace: Namespace.ID?
    var commandPaletteHandoff = BrowserCommandPaletteHandoff.neither

    /// Where the bar's buttons are: beside the address here, or in the side
    /// toolbar, which leaves the address on its own over the page.
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: isShrunk ? 0 : MobileBrowserChromeLayout.compactToolbarSpacing) {
            run(\.before, toward: .leading)

            MobileSplitBubbleBar(
                cards: canSwipeTabs ? browser.shownCards : [],
                shownTabID: browser.shownTab?.id,
                swipe: tabSwipe,
                favicons: browser.core.state.favicons,
                profileID: browser.shownSpace?.profileID,
                isGathered: isShrunk || isEdited,
                step: stepTab
            ) {
                if let context {
                    addressBar.modifier(MobileBarPieceEditing(piece: .address, bar: context.bar, speaks: false))
                } else {
                    addressBar
                }
            }
            .modifier(CrestBoundaryShake(hits: tabSwipe.boundaryHits))

            run(\.after, toward: .trailing)
        }
        // An edit parts the buttons live, and shakes a bar it finds full.
        .animation(CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: context?.bar.layout)
        .modifier(CrestBoundaryShake(hits: context?.bar.editing.refusals ?? 0))
        .labelStyle(.iconOnly)
        .font(
            .system(
                size: MobileBrowserChromeLayout.compactToolbarSymbolSize,
                weight: .semibold
            )
        )
        .padding(
            .horizontal,
            MobileBrowserChromeLayout.compactToolbarHorizontalPadding
        )
        .padding(
            windowButtonsEdge == .trailing ? .trailing : .leading,
            isShrunk || windowButtonsEdge == nil ? 0 : MobileBrowserChromeLayout.windowButtonsRoom
        )
        .padding(
            .vertical,
            MobileBrowserChromeLayout.compactToolbarVerticalPadding
        )
        .frame(maxWidth: .infinity)
        .modifier(
            MobileTabSwipeGesture(
                swipe: tabSwipe, isEnabled: canSwipeTabs && !isAddressEditing && !isEdited, neighbors: swipeNeighbors,
                land: showSwipedTab)
        )
        // The editor under the bar takes its touches, and lasts while the
        // buttons it moves come and go.
        .allowsHitTesting(!isEdited)
    }

    // MARK: - Actions - Drawing

    /// Whether the bar's editor is open, which has every touch on the bar.
    private var isEdited: Bool { context?.bar.editing.isActive == true }

    private var addressBar: some View {
        MobileCompactAddressBar(
            browser: browser,
            text: $address,
            isEditing: $isAddressEditing,
            isSecure: PageSecurity.isSecure(
                page: pageActions?.activePage?.live, storedAddress: browser.shownTab?.url),
            progress: pageActions?.activePage?.estimatedProgress ?? 0,
            isLoading: pageActions?.activePage?.live.isLoading == true,
            pageActions: pageActions,
            context: context,
            isShrunk: isShrunk,
            showToolbar: showToolbar,
            transition: transition,
            transitionEnded: isEdited ? { _ in } : compactTransitionEnded,
            beginNewTab: beginNewTab,
            submit: submitAddress,
            stepTab: tabStep,
            openPalette: openPalette,
            isPaletteShown: isPaletteShown,
            commandSurfaceNamespace: commandSurfaceNamespace,
            commandPaletteHandoff: commandPaletteHandoff
        )
    }

    /// The buttons on one side of the address, which slide out toward `edge`
    /// and leave their room as the bar shrinks.
    @ViewBuilder
    private func run(_ side: KeyPath<BarFitted, [BarPiece]>, toward edge: HorizontalEdge) -> some View {
        if let context, !controlPlacement.movesControlsToToolbar, !context.fitted[keyPath: side].isEmpty {
            MobileBarRun(pieces: context.fitted[keyPath: side], context: context)
                .fixedSize()
                .offset(x: isShrunk && !reduceMotion ? edge.outward(MobileBrowserChromeLayout.shrunkRunTravel) : 0)
                .animation(reduceMotion ? CrestMotion.reducedMotionFade : CrestMotion.toolbar) {
                    $0.opacity(isShrunk ? 0 : 1)
                }
                // As tall as the capsule too, which then rests where the bar's
                // own edge is.
                .frame(
                    width: isShrunk ? 0 : nil, height: isShrunk ? MobileBrowserChromeLayout.capsuleHeight : nil,
                    alignment: edge == .leading ? .leading : .trailing
                )
                .allowsHitTesting(!isShrunk)
                .accessibilityHidden(isShrunk)
        }
    }

    // MARK: - Actions - Stepping

    /// VoiceOver's way to the tab before or after, where the bar may swipe.
    private var tabStep: ((AdjacentDirection) -> Void)? {
        guard canSwipeTabs else { return nil }
        return stepTab
    }

    /// Moves one tab `direction` as a swipe would, for VoiceOver and a split's
    /// bubbles.
    private func stepTab(_ direction: AdjacentDirection) {
        tabSwipe.step(direction, reduceMotion: reduceMotion, neighbors: swipeNeighbors, land: showSwipedTab)
    }
}

import SwiftUI

/// The iPadOS content area when it is laying its pages out as a row of cards.
///
/// Usually that means a group of more than one member. It also means a lone tab
/// with a drag in flight over it: the row is what a drop placeholder can open
/// beside, so `MobileRegularPageSurface` switches to it for the length of the
/// drag and this surface draws a one-card row without treating it as a special
/// case — the same thing `BrowserSplitColumnsView` does for macOS.
///
/// The regular half of `MobileRegularPageSurface`'s branch, and the iPad's use of
/// the very same `BrowserSplitColumnsView` macOS lays out — which is the point of
/// the container being shared. What the platform supplies is the card interior
/// and the two things the single detail surface attaches to its one surface: the
/// utility-fan dismissal on web-content interaction, and the per-card decision
/// about a transparent interior.
///
/// Pages that don't fit side by side stand one under another,
/// except across an upright fold, whose two sides divide them, and over the
/// cards of a phone stood like a laptop.
///
/// Every column is visible, so every column loads. `prepareSplitCardPages()` runs
/// on the membership change rather than per card, because there is no lazy
/// materialization here to hang it off.
struct MobileSplitColumnsPageSurface: View {
    @Environment(\.browserWindowCornerRadius) private var windowCornerRadius
    @Environment(\.browserSidebarEdge) private var sidebarEdge
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.mobileBrowserFold) private var fold
    @Environment(\.mobilePagesMayStack) private var mayStackPages
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    /// Where the row sits, for lining its pages up with a fold.
    @State private var globalFrame = CGRect.zero
    let model: MobileBrowserRootModel
    let space: SpaceModel
    let members: [TabStateModel]
    let adjoinsSidebar: Bool
    /// Whether a Peek or a Quick Window lies over the cards, so a tap in it is
    /// not one on the card beneath.
    let isCovered: Bool
    /// The slot a drag out of the sidebar would drop a card into.
    /// `MobileRegularPageSurface` owns the decision; the row only draws it.
    let placeholderIndex: Int?

    private var appearance: BrowserChromeAppearance { .device(windowCornerRadius: windowCornerRadius) }

    var body: some View {
        BrowserSplitColumnsView(
            members: members,
            focusedTabID: model.browser.shownTab?.id,
            frameInsets: frameInsets,
            accent: space.settings.paint.primary.color,
            placeholderIndex: placeholderIndex,
            // "Fancy Move" is a pointer gesture: ⇧⌘-held mouse-down, and a
            // card that follows a cursor. iPadOS reorders its cards from the
            // member menu instead, so the row here is never carrying one.
            liftedTabID: nil,
            widthTransaction: foldFractions.map { .constant(BrowserSplitWidthTransaction(persistedFractions: $0)) }
                ?? model.splitWidthTransactionBinding,
            settledCards: foldFractions == nil ? model.browser.windowModel?.cards(in: space.id) : nil,
            // The fold's columns are never the person's, so none are kept.
            onResizeCommit: foldFractions == nil ? model.commitSplitColumnFractions : { _ in },
            onFocus: model.focusSplitCard,
            usesTransparentInnerSurface: usesTransparentInnerSurface,
            content: { member, _ in
                MobileSplitCardContent(
                    member: member,
                    space: space,
                    browser: model.browser,
                    pages: model.pages,
                    viewport: .inline,
                    failureLayout: .regular,
                    handleInteraction: {
                        model.navigation.utilityPresentation
                            .dismiss()
                        model.navigation.handleRegularPageInteraction()
                    },
                    requestFocus: { if !isCovered { model.focusSplitCard(member.id) } }
                )
                .clearsWindowButtons()
                // Where this card sits, in the space a drag resolves in, so a
                // tab dropped on the row lands in the slot the finger is
                // actually over. The Space rides along because the registry
                // outlives the presentation that filled it.
                .browserSplitDropCardFrame(
                    tabID: member.id,
                    assignment: BrowserSpaceRuntimeAssignment(space: space),
                    state: model.sidebarInteraction.sidebarReorderState
                )
            }
        )
        .overlay { swipeBorder }
        .environment(\.browserSplitUsesBorderlessFrame, appearance.borderless)
        .environment(\.browserSplitInterCardGap, interCardGap)
        .environment(\.browserSplitStacksCards, mayStackPages)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            globalFrame = frame
        }
        .modifier(
            BrowserPlatformObservedTapModifier {
                model.navigation.utilityPresentation.dismiss()
                model.navigation.handleRegularPageInteraction()
            }
        )
        .onChange(of: members.map(\.id), initial: true) { _, _ in
            model.prepareSplitCardPages()
        }
    }

    /// The frame beside the pages, where a swipe in steps the history of the
    /// page it comes in on: of the first and the last at their own sides, or of
    /// each at both where they stand one under another.
    @ViewBuilder
    private var swipeBorder: some View {
        if stacksPages {
            VStack(spacing: BrowserSplitLayoutMetrics.interCardGap) {
                ForEach(members) { member in
                    let page = residentPage(of: member)
                    MobileHistorySwipeBorder(insets: frameInsets, leadingPage: page, trailingPage: page)
                        .frame(maxHeight: .infinity)
                }
            }
            .padding(.top, frameInsets.top)
            .padding(.bottom, frameInsets.bottom)
        } else {
            MobileHistorySwipeBorder(
                insets: frameInsets,
                leadingPage: members.first.flatMap(residentPage(of:)),
                trailingPage: members.last.flatMap(residentPage(of:))
            )
        }
    }

    /// Whether the pages stand one under another now.
    private var stacksPages: Bool {
        mayStackPages
            && BrowserSplitColumnLayout.stacks(
                cardCount: members.count,
                containerWidth: globalFrame.width - frameInsets.leading - frameInsets.trailing
            )
    }

    private var frameInsets: EdgeInsets {
        controlPlacement.pageInsets(
            appearance.pageInsets(docked: adjoinsSidebar, at: sidebarEdge, direction: layoutDirection)
        )
    }

    /// Columns that meet in the fold while the display is folded, or nil to
    /// keep the split's own.
    private var foldFractions: [Double]? {
        guard let fold else { return nil }
        let insets = frameInsets
        let row = CGRect(
            x: globalFrame.minX + (layoutDirection == .rightToLeft ? insets.trailing : insets.leading),
            y: globalFrame.minY,
            width: globalFrame.width - insets.leading - insets.trailing,
            height: globalFrame.height
        )
        return fold.columnFractions(
            memberCount: members.count,
            across: row,
            direction: layoutDirection,
            gap: foldGap(fold)
        )
    }

    /// The space between cards: the whole fold while the pages meet in it,
    /// so neither reaches into the crease.
    private var interCardGap: CGFloat {
        guard let fold, foldFractions != nil else { return BrowserSplitLayoutMetrics.interCardGap }
        return foldGap(fold)
    }

    private func foldGap(_ fold: MobileBrowserFold) -> CGFloat {
        max(BrowserSplitLayoutMetrics.interCardGap, fold.frame.width)
    }

    private func residentPage(of member: TabStateModel) -> MobileBrowserPage? {
        model.pages.residentPage(
            matching: BrowserTabRuntimeAssignment(
                tabID: member.id,
                spaceID: space.id,
                profileID: space.profileID
            )
        )
    }

    /// The transparent-interior decision, made per card rather than once for the
    /// window: a start-page or not-yet-committed card shows the Space's atmosphere
    /// through it while loaded neighbours keep their page background.
    private func usesTransparentInnerSurface(_ member: TabStateModel) -> Bool {
        let page = residentPage(of: member)
        return BrowserPageSurfacePresentation.usesTransparentInnerSurface(
            isStartPage: member.surface == .startPage,
            hasActivePage: page != nil,
            completedNavigationCount: page?.completedNavigationCount ?? 0
        )
    }
}

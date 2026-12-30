import SwiftUI

/// Crest's split-view layout manager: an ordered row of cards, the gaps between
/// them, and the dividers that live in those gaps.
///
/// The view owns geometry and nothing else. Widths come from
/// `BrowserSplitColumnLayout`, membership comes from the session, and what a
/// card actually shows comes from `content` — which is what lets macOS hand it
/// live web views and iPadOS hand it its own hosts without either platform
/// re-deriving a column. The single-card case is deliberately not special: a
/// window presenting one tab is a one-column split with no dividers and no
/// focus ring.
///
/// Four conventions the callers depend on:
///
/// - The outer page insets are applied here, once, so a card can wrap itself in
///   `BrowserRootContentSurface` with zero insets of its own and the row still
///   reads as the single evenly inset page surface it replaces. Inter-card
///   breathing room is the gap, never a card's padding.
/// - A drag's drop placeholder is a column, not an ornament. Members and
///   placeholder are one `BrowserSplitColumnSlot` list, so the same `HStack`,
///   the same gap, the same surface, and the same width arithmetic serve both,
///   and the slot under the pointer is already the exact width and position the
///   card that lands in it will have.
/// - `ForEach` identity distinguishes cards, the placeholder, and the panel, so a
///   focus change, a resize, a neighbour arriving, or the drop itself updates a
///   card's host rather than remounting it. A remounted host would hand a live
///   `WKWebView` to a second superview. A card is its member's tab, except that
///   a lone card stays the same card when another tab is shown alone
///   (`BrowserSplitCardIdentities`), so a tab switch swaps the page in its host.
/// - A card carried out of the row on the pointer is *not* a fourth kind of
///   slot. It is still its own member, at whichever position the gap has reached,
///   and it simply stops drawing. That is what lets a whole reorder happen with
///   the lifted card's host, and the live web view inside it, untouched — and it
///   is why the row is already in the order the drop commits before the session
///   has heard about it.
/// - Where the platform lets the row stack its cards
///   (`browserSplitStacksCards`), slots that don't fit side by side stand one
///   under another instead, each as wide as the row and all equally tall. Only
///   the layout around the cards changes, never a card's place in the tree, so
///   a page keeps what was typed in it, and the widths the person gave the
///   cards wait until they fit side by side again.
///
/// The row is also the coordinate space every divider drag is measured in. It
/// declares `BrowserSplitResizeSpace` here, once, because it is the last thing
/// in the hierarchy that stays put while fractions change: the handles below it
/// are positioned from those fractions and travel with the boundaries they move.
/// A resize also writes without an implicit animation — the settle animation
/// below belongs to a column opening or closing, not to pointer tracking, which
/// has to land on the frame it was measured for.
struct BrowserSplitColumnsView<Member: Identifiable, Content: View, Panel: View>: View where Member.ID == UUID {
    // MARK: - Types

    /// One slot of the row under the identity its column keeps.
    private struct Column: Identifiable {
        let index: Int
        let slot: BrowserSplitColumnSlot<Member>
        let id: BrowserSplitColumnSlotID
    }

    // MARK: - Variables

    /// The presented cards, in session member order.
    let members: [Member]
    /// The one card browser chrome speaks for.
    let focusedTabID: UUID?
    /// The page insets the whole row sits inside, leading-zeroed when the row
    /// adjoins a docked sidebar.
    let frameInsets: EdgeInsets
    /// The Space accent the focus ring is drawn in.
    let accent: Color
    /// Where a drag in flight would insert a card, in `0...members.count`.
    /// Anything else — including `nil` — lays the row out with no placeholder.
    let placeholderIndex: Int?
    /// The member currently carried on the pointer, if any. `members` already
    /// holds it at the slot the gap has reached; this is what makes that slot
    /// read as the gap — an empty column of exactly the size and position the
    /// card will drop back into.
    let liftedTabID: UUID?
    @Binding var widthTransaction: BrowserSplitWidthTransaction
    var settledCards: ShownCards?
    /// The fractions a completed divider drag settled on, worth persisting.
    let onResizeCommit: (BrowserSplitWidthTransaction.Resize) -> Void
    /// A request to make one card the focused one.
    let onFocus: (UUID) -> Void
    let usesTransparentInnerSurface: (Member) -> Bool
    @ViewBuilder let content: (Member, Bool) -> Content
    let panel: BrowserSplitPanelColumn?
    let onPanelResizeCommit: (CGFloat) -> Void
    @ViewBuilder let panelContent: Panel

    @Environment(\.browserWindowCornerRadius) private var windowCornerRadius
    @Environment(\.browserSplitUsesBorderlessFrame) private var borderless
    @Environment(\.browserBorderlessPageCornerRadius) private var borderlessCornerRadius
    @Environment(\.browserPagePassesUnderFrame) private var passesUnderFrame
    @Environment(\.browserSplitInterCardGap) private var interCardGap
    @Environment(\.browserSplitStacksCards) private var stacksCards
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var panelWidthTransaction = BrowserSplitPanelWidthTransaction()
    @State private var cardIdentities = BrowserSplitCardIdentities()
    @State private var topSectionSlideOffset: CGFloat = 0
    /// What glides the page instead, where its host moves it outside SwiftUI.
    @Environment(\.browserPageTopGlide) private var topGlide

    private var appearance: BrowserChromeAppearance { .device(windowCornerRadius: windowCornerRadius) }

    var body: some View {
        let cards = cardIdentities.cards(for: members.map(\.id))
        let currentRowInsets = rowInsets
        GeometryReader { proxy in
            columns(in: proxy.size, cards: cards)
        }
        .padding(currentRowInsets)
        .onChange(of: settledCards, initial: true) { _, cards in
            if let cards { widthTransaction.synchronize(with: cards) }
        }
        .offset(y: topSectionSlideOffset)
        .clipped()
        .onChange(of: currentRowInsets.top) { oldTop, newTop in
            let delta = oldTop - newTop
            guard abs(delta) > 0.5, !reduceMotion else {
                topSectionSlideOffset = 0
                return
            }
            if let topGlide {
                topGlide.glide(from: delta, along: CrestMotion.chromeSpring)
                return
            }
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                topSectionSlideOffset = delta
            }
            withAnimation(CrestMotion.chrome) {
                topSectionSlideOffset = 0
            }
        }
        // A card joining, leaving or moving settles with the row's motion; a
        // tab switch, which shows another page alone or trades a lone page for
        // cards it shares nothing with, lands at once, as it does outside a
        // split.
        .animation(
            cardIdentities.settles ? CrestMotion.collection.unlessReducingMotion(reduceMotion) : nil,
            value: members.map { cards[$0.id] ?? $0.id }
        )
        // The drop column opening, moving between gaps, and closing again, and
        // the extension panel arriving or leaving, settle with the same motion
        // a member joining or leaving does.
        .animation(
            CrestMotion.collection.unlessReducingMotion(reduceMotion),
            value: BrowserSplitAddedColumns(placeholderIndex: resolvedPlaceholderIndex, includesPanel: panel != nil)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Split View Columns")
        .onChange(of: panel) {
            panelWidthTransaction = BrowserSplitPanelWidthTransaction()
        }
    }

    private func columns(in container: CGSize, cards: [UUID: UUID]) -> some View {
        let stackedHeight = stackedCardHeight(in: container)
        let isStacked = stackedHeight != nil
        let widths =
            isStacked ? slots.map { _ in container.width } : slotWidths(containerWidth: container.width)
        let memberWidth = memberContainerWidth(containerWidth: container.width)
        return ZStack(alignment: .leading) {
            cardRow(widths: widths, stackedHeight: stackedHeight, cards: cards)
            if !isStacked {
                dividers(cardWidths: widths, containerWidth: memberWidth)
            }
            if panel != nil, resolvedPlaceholderIndex == nil, liftedTabID == nil,
                let panelWidth = widths.last, panelWidth > 0
            {
                panelDivider(cardWidths: widths, panelWidth: panelWidth)
            }
        }
        .coordinateSpace(BrowserSplitResizeSpace.coordinateSpace)
        // Cards coming to stand one under another, or side by side again,
        // settle as a card joining or leaving does.
        .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: isStacked)
        // The boundary under a finger goes with the dividers, so the widths go
        // back to those last let go of.
        .onChange(of: isStacked) { widthTransaction.cancel() }
    }

    /// The cards side by side, or one under another at `stackedHeight` each.
    private func cardRow(widths: [CGFloat], stackedHeight: CGFloat?, cards: [UUID: UUID]) -> some View {
        let arrangement =
            stackedHeight == nil
            ? AnyLayout(HStackLayout(spacing: interCardGap)) : AnyLayout(VStackLayout(spacing: interCardGap))
        return arrangement {
            ForEach(columns(cards: cards)) { column in
                columnSlot(
                    column.slot,
                    width: width(at: column.index, in: widths),
                    height: stackedHeight
                )
                .environment(\.browserSplitCardIsAtTop, stackedHeight == nil || column.index == 0)
                .zIndex(cardZIndex(for: column.slot))
            }
        }
    }

    /// The row's slots, each under the identity its column keeps: a member's
    /// card, the placeholder or the panel.
    private func columns(cards: [UUID: UUID]) -> [Column] {
        slots.enumerated().map { index, slot -> Column in
            guard case .member(let member) = slot else { return Column(index: index, slot: slot, id: slot.id) }
            return Column(index: index, slot: slot, id: .member(cards[member.id] ?? member.id))
        }
    }

    /// One column: the shared page surface, at the width the row gave it and
    /// the row's own height or its share of a stack's, with the adornments only
    /// a real member carries.
    @ViewBuilder
    private func columnSlot(
        _ slot: BrowserSplitColumnSlot<Member>,
        width: CGFloat,
        height: CGFloat?
    ) -> some View {
        let surface = slotSurface(slot).frame(width: width, height: height)

        switch slot {
        case .member(let member):
            // One case for a card on show and the gap a carried one leaves, so
            // picking a card up and letting it go never remounts it. The gap
            // wears none of the adornments of a card that is present — no focus
            // ring around an empty column — and it leaves the accessibility tree
            // for as long as the carry lasts: a card somebody is holding on the
            // pointer is not one of the cards on show.
            let isGap = member.id == liftedTabID
            surface
                .overlay {
                    if members.count > 1, !isGap {
                        BrowserSplitCardFocusIndicator(
                            isFocused: member.id == focusedTabID,
                            accent: accent,
                            cornerRadius: borderless
                                ? borderlessCornerRadius
                                : max(0, appearance.framedPageCornerRadius - ringInset)
                        )
                        .padding(ringInset)
                    }
                }
                .accessibilityAction(named: "Focus This Split View Card") {
                    onFocus(member.id)
                }
                .accessibilityHidden(isGap)
        case .placeholder:
            surface
                // The drag that summoned it owns every event, so the column
                // neither hit-tests nor announces itself twice.
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Add to Split View")
        case .panel:
            surface
        }
    }

    /// How far inside its card the focus ring lies: on the card's own edge at
    /// rest, and on the page's while the card slides beneath a still frame,
    /// which would cut the ring anywhere further out.
    private var ringInset: CGFloat { passesUnderFrame && !borderless ? appearance.seamWidth : 0 }

    /// The page surface every column wears, member or not. A drop placeholder
    /// that borrowed a border of its own would read as a different kind of thing
    /// from the card about to replace it; this is that card's surface, already
    /// drawn.
    private func slotSurface(_ slot: BrowserSplitColumnSlot<Member>) -> some View {
        let isGap = slot.member.map { $0.id == liftedTabID } ?? false
        return BrowserRootContentSurface(
            // Every card shares the radius of the cards in the window's
            // corners, so the row reads as one set of pages.
            cornerRadius: borderless ? borderlessCornerRadius : appearance.framedPageCornerRadius,
            seamWidth: borderless ? 0 : appearance.seamWidth,
            frameInsets: EdgeInsets(),
            usesTransparentInnerSurface: isGap
                // An empty column is not a page that draws its own atmosphere,
                // whether it is empty because nothing has arrived yet or because
                // its card is out on the pointer.
                ? false
                : slot.member.map(usesTransparentInnerSurface) ?? false,
            showsBoundary: !borderless
        ) {
            switch slot {
            case .member(let member):
                // Transparent rather than removed, and deliberately not
                // `hidden()`. The card has to keep its host — a remount would
                // hand a live `WKWebView` to a second superview — and a web view
                // AppKit considers hidden reports itself hidden to the page as
                // well, which would pause its media and fire a visibility change
                // every time somebody rearranged a column.
                content(member, member.id == focusedTabID)
                    .opacity(isGap ? 0 : 1)
            case .placeholder:
                BrowserSplitPlaceholderCard()
            case .panel:
                panelContent
            }
        }
    }

    private func dividers(
        cardWidths: [CGFloat],
        containerWidth: CGFloat
    ) -> some View {
        ForEach(dividerIndices, id: \.self) { index in
            BrowserSplitCardResizeHandle(
                dividerIndex: index,
                resize: { delta in
                    resize(dividerIndex: index, delta: delta, containerWidth: containerWidth)
                },
                commit: {
                    guard let committed = widthTransaction.commit() else { return }
                    onResizeCommit(committed)
                },
                begin: { widthTransaction.cancel() },
                cancel: { widthTransaction.cancel() }
            )
            // SwiftUI mirrors an offset itself where the app reads right to
            // left.
            .offset(
                x: BrowserSplitColumnLayout.dividerLeadingDistance(
                    after: index,
                    cardWidths: cardWidths,
                    gap: interCardGap
                )
            )
        }
    }

    /// Moves one boundary to where the pointer has taken it, this frame.
    ///
    /// Explicitly unanimated. The row carries a settle animation for slots
    /// arriving and leaving, and while that animation is keyed on the slot list
    /// rather than on widths, an inherited transaction from anywhere above would
    /// interpolate the boundary toward a pointer that has already moved on. A
    /// drag has to land on the geometry it was measured against.
    private func resize(dividerIndex: Int, delta: CGFloat, containerWidth: CGFloat) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if let settledCards { widthTransaction.synchronize(with: settledCards) }
            widthTransaction.resize(
                dividerIndex: dividerIndex, delta: delta, containerWidth: containerWidth, gap: interCardGap
            )
        }
    }

    private func panelDivider(cardWidths: [CGFloat], panelWidth: CGFloat) -> some View {
        BrowserSplitCardResizeHandle(
            dividerIndex: members.count - 1,
            resize: resizePanel,
            commit: commitPanelResize,
            accessibilityTitle: "Resize Extension Side Panel",
            accessibilityMeasurement: "\(Int(panelWidth)) points",
            accessibilityDirection: -1
        )
        .offset(
            x: BrowserSplitColumnLayout.dividerLeadingDistance(
                after: members.count - 1, cardWidths: cardWidths, gap: interCardGap
            ))
    }

    private func resizePanel(delta: CGFloat) {
        guard let panel else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            panelWidthTransaction.resize(startingAt: panel.requestedWidth, delta: delta)
        }
    }

    private func commitPanelResize() {
        guard let width = panelWidthTransaction.commit() else { return }
        onPanelResizeCommit(width)
    }

    /// The gaps that carry a divider: one after every card but the last.
    ///
    /// A gesture in flight has none. The pointer already belongs to that gesture
    /// — a drag from the sidebar, or a card being carried between its neighbours
    /// — and a handle offered under a pointer that is busy is a resize nobody can
    /// start. The drop placeholder has moved every boundary as well.
    private var dividerIndices: [Int] {
        guard resolvedPlaceholderIndex == nil,
            liftedTabID == nil,
            members.count > 1
        else { return [] }
        return Array(0..<(members.count - 1))
    }

    /// The page insets the row sits inside.
    private var rowInsets: EdgeInsets { frameInsets }

    private var slots: [BrowserSplitColumnSlot<Member>] {
        BrowserSplitColumnSlot.slots(
            members: members,
            placeholderIndex: placeholderIndex,
            includesPanel: panel != nil
        )
    }

    /// The height of each card in a stack, an equal share of `container`, or nil
    /// where the cards stand side by side. The placeholder counts, so a drag
    /// opens the row its drop leaves, while a row with the extension panel beside
    /// its cards never stacks them.
    private func stackedCardHeight(in container: CGSize) -> CGFloat? {
        let count = slots.count
        guard stacksCards, panel == nil,
            BrowserSplitColumnLayout.stacks(cardCount: count, containerWidth: container.width, gap: interCardGap)
        else { return nil }
        return max(0, container.height - interCardGap * CGFloat(count - 1)) / CGFloat(count)
    }

    /// One width per slot, placeholder included.
    ///
    /// A drag asks the same arithmetic the drop will: the fractions the joining
    /// card produces, spread across the same container. Nothing about the row
    /// changes on release except which view occupies the column.
    private func slotWidths(containerWidth: CGFloat) -> [CGFloat] {
        BrowserSplitColumnLayout.slotWidths(
            containerWidth: containerWidth, fractions: slotFractions, panelWidth: requestedPanelWidth,
            gap: interCardGap)
    }

    private func memberContainerWidth(containerWidth: CGFloat) -> CGFloat {
        guard panel != nil else { return containerWidth }
        return BrowserSplitPanelLayout.memberContainerWidth(
            containerWidth: containerWidth,
            panelWidth: resolvedPanelWidth(containerWidth: containerWidth),
            gap: interCardGap
        )
    }

    /// The width the panel asks for, a drag of its divider's while there is
    /// one, or nil without a panel.
    private var requestedPanelWidth: CGFloat? {
        panel.map { panelWidthTransaction.width ?? $0.requestedWidth }
    }

    private func resolvedPanelWidth(containerWidth: CGFloat) -> CGFloat {
        BrowserSplitPanelLayout.resolvedWidth(
            requestedWidth: requestedPanelWidth ?? BrowserSplitPanelLayoutMetrics.defaultWidth,
            containerWidth: containerWidth,
            memberCount: members.count + (resolvedPlaceholderIndex == nil ? 0 : 1),
            gap: interCardGap
        )
    }

    private var slotFractions: [Double] {
        guard let placeholderIndex = resolvedPlaceholderIndex else {
            return resolvedFractions
        }
        return BrowserSplitColumnLayout.fractionsInserting(
            at: placeholderIndex,
            into: resolvedFractions
        )
    }

    private var resolvedFractions: [Double] {
        widthTransaction.shares(drawing: members.map(\.id), cards: settledCards)
    }

    private var resolvedPlaceholderIndex: Int? {
        guard let placeholderIndex,
            placeholderIndex >= 0,
            placeholderIndex <= members.count
        else { return nil }
        return placeholderIndex
    }

    private func width(at index: Int, in widths: [CGFloat]) -> CGFloat {
        widths.indices.contains(index) ? widths[index] : 0
    }

    private func cardZIndex(for slot: BrowserSplitColumnSlot<Member>) -> Double {
        guard case .member(let member) = slot,
            member.id == focusedTabID
        else { return BrowserSplitLayoutMetrics.restingCardZIndex }
        return BrowserSplitLayoutMetrics.focusedCardZIndex
    }
}

extension BrowserSplitColumnsView where Panel == EmptyView {
    init(
        members: [Member], focusedTabID: UUID?, frameInsets: EdgeInsets,
        accent: Color, placeholderIndex: Int?, liftedTabID: UUID?,
        widthTransaction: Binding<BrowserSplitWidthTransaction>, settledCards: ShownCards? = nil,
        onResizeCommit: @escaping (BrowserSplitWidthTransaction.Resize) -> Void,
        onFocus: @escaping (UUID) -> Void,
        usesTransparentInnerSurface: @escaping (Member) -> Bool,
        @ViewBuilder content: @escaping (Member, Bool) -> Content
    ) {
        self.init(
            members: members, focusedTabID: focusedTabID, frameInsets: frameInsets,
            accent: accent, placeholderIndex: placeholderIndex, liftedTabID: liftedTabID,
            widthTransaction: widthTransaction, settledCards: settledCards, onResizeCommit: onResizeCommit,
            onFocus: onFocus, usesTransparentInnerSurface: usesTransparentInnerSurface,
            content: content, panel: nil, onPanelResizeCommit: { _ in },
            panelContent: { EmptyView() }
        )
    }
}

// Default preserves the mobile and embedded split presentation.
extension EnvironmentValues {
    @Entry var browserSplitUsesBorderlessFrame = false
    /// Whether the page slides beneath a frame that stands still over it, as
    /// Spaces change, rather than wearing its own.
    @Entry var browserPagePassesUnderFrame = false
    /// The space between cards: wider where a display's fold runs between
    /// them, so neither page reaches into the crease.
    @Entry var browserSplitInterCardGap = BrowserSplitLayoutMetrics.interCardGap
    /// Whether cards that don't fit side by side stand one under another,
    /// rather than running off the row's end.
    @Entry var browserSplitStacksCards = false
    /// Whether a card reaches the row's top, which every card does but those
    /// under the first of a stack.
    @Entry var browserSplitCardIsAtTop = true
}

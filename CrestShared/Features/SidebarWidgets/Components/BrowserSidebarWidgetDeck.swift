import SwiftUI

/// The widgets one behind another in one look, the front one whole and the
/// next ones' edges below it. A drag flips between them.
struct BrowserSidebarWidgetDeck: View {
    let deck: SidebarWidgetDeck
    let source: BrowserSidebarWidgetSource
    let cycle: (BrowserSidebarWidgetCarouselDirection) -> Void
    /// Whether the widgets show as their cards or as their compact faces.
    var look = WidgetLook.full
    /// Switches the deck to its cards, or nil where the deck has one look.
    var showFull: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How tall the front widget stood when it was last measured in each look.
    /// One leaving as the look changes measures only the look it wears.
    @State private var frontHeights: [WidgetLook: CGFloat] = [:]
    @State private var dragOffset: CGFloat = 0

    /// How tall the front widget stands, or nil until it is measured in the
    /// look the deck shows.
    private var activeCardHeight: CGFloat? { frontHeights[look] }

    var body: some View {
        cardStack
            .frame(maxWidth: .infinity)
            .frame(height: activeCardHeight)
            .fixedSize(horizontal: false, vertical: activeCardHeight == nil)
            .padding(.bottom, reservedPeek)
            .contentShape(.rect)
            // Dragging takes precedence over card buttons; taps still reach them.
            .highPriorityGesture(deckDragGesture, including: .all)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Widget deck")
            .accessibilityValue(accessibilityValue)
            .accessibilityAction(named: "Previous Widget") { cycle(.previous) }
            .accessibilityAction(named: "Next Widget") { cycle(.next) }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    cycle(.next)
                case .decrement:
                    cycle(.previous)
                @unknown default:
                    break
                }
            }
            .animation(deckAnimation, value: deck.selectedID)
            .animation(deckAnimation, value: activeCardHeight)
    }

    private var cardStack: some View {
        ZStack(alignment: .top) {
            ForEach(Array(deckOrder.enumerated()), id: \.element.id) { depth, card in
                placed(card, depth: depth)
            }
        }
    }

    /// The widget's card or its compact face, as the deck's look has it.
    @ViewBuilder
    private func presentedCard(
        for card: SidebarWidgetCard,
        depth: Int
    ) -> some View {
        let fixedHeight = depth == 0 ? nil : activeCardHeight
        if look.showsCards {
            measured(
                BrowserSidebarWidgetCard(
                    card: card,
                    depth: depth,
                    fixedHeight: fixedHeight,
                    source: source
                ),
                isFront: depth == 0
            )
        } else {
            measured(
                BrowserSidebarWidgetCompactFace(
                    card: card,
                    source: source,
                    showFull: showFull,
                    depth: depth,
                    fixedHeight: fixedHeight
                ),
                isFront: depth == 0
            )
        }
    }

    /// `face`, measured while it is the front one, which keeps the height its
    /// content needs even as the deck around it shrinks to the other look.
    private func measured(_ face: some View, isFront: Bool) -> some View {
        face
            .fixedSize(horizontal: false, vertical: isFront)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { updateActiveCardHeight($0, isFront: isFront) }
            .transition(.opacity)
    }

    private func placed(_ card: SidebarWidgetCard, depth: Int) -> some View {
        let isFront = depth == 0
        return presentedCard(for: card, depth: depth)
            .scaleEffect(
                BrowserSidebarWidgetDeckStyle.scale(forDepth: depth).unlessReducingMotion(reduceMotion),
                anchor: .top
            )
            .offset(
                cardOffset(
                    forDepth: depth,
                    trackedTranslation: isFront ? dragOffset : 0
                )
            )
            .opacity(BrowserSidebarWidgetDeckStyle.opacity(forDepth: depth))
            .zIndex(Double(BrowserSidebarWidgetDeckStyle.visibleDepth - depth))
            .allowsHitTesting(isFront)
            .accessibilityHidden(!isFront)
            .transition(
                reduceMotion
                    ? .opacity
                    : .opacity.combined(with: .scale(scale: 0.97))
            )
    }

    private var deckOrder: [SidebarWidgetCard] {
        // The selected card first, then the cards it will flip to, wrapping
        // until the visible depth is filled.
        let visibleDepth = BrowserSidebarWidgetDeckStyle.visibleDepth
        let cards = deck.cards
        let start = cards.firstIndex { $0.id == deck.selectedID } ?? cards.startIndex
        return (0..<min(visibleDepth, cards.count)).map { cards[(start + $0) % cards.count] }
    }

    private var reservedPeek: CGFloat {
        CGFloat(BrowserSidebarWidgetDeckStyle.deckDepth(cardCount: deck.cards.count))
            * BrowserSidebarWidgetDeckStyle.layerPeek
    }

    private var deckAnimation: Animation? {
        CrestMotion.spaceSwipe.unlessReducingMotion(reduceMotion)
    }

    private var deckDragGesture: some Gesture {
        DragGesture(minimumDistance: CrestSpacing.small)
            .onChanged { value in
                guard deck.cards.count > 1 else { return }
                dragOffset = BrowserSidebarWidgetDeckStyle.draggedOffset(
                    forTranslation: primaryTranslation(value.translation)
                )
            }
            .onEnded { value in
                let direction =
                    deck.cards.count > 1
                    ? BrowserSidebarWidgetDeckStyle.dragCommitDirection(
                        translation: primaryTranslation(value.translation),
                        predictedEndTranslation: primaryTranslation(
                            value.predictedEndTranslation
                        )
                    )
                    : nil
                withAnimation(deckAnimation) {
                    dragOffset = 0
                    if let direction { cycle(direction) }
                }
            }
    }

    private func primaryTranslation(_ translation: CGSize) -> CGFloat {
        BrowserSidebarWidgetDeckGestureAxis.current.primaryTranslation(of: translation)
    }

    private func cardOffset(
        forDepth depth: Int,
        trackedTranslation: CGFloat
    ) -> CGSize {
        BrowserSidebarWidgetDeckGestureAxis.current.cardOffset(
            trackedTranslation: trackedTranslation,
            slotOffset: slotOffset(forDepth: depth)
        )
    }

    private var accessibilityValue: String {
        guard let selectedIndex = deck.cards.firstIndex(where: { $0.id == deck.selectedID }) else {
            return "\(deck.cards.count) widgets"
        }
        return "Widget \(selectedIndex + 1) of \(deck.cards.count)"
    }

    private func slotOffset(forDepth depth: Int) -> CGFloat {
        BrowserSidebarWidgetDeckStyle.slotOffset(
            forDepth: depth,
            cardHeight: activeCardHeight
        )
    }

    private func updateActiveCardHeight(
        _ measuredHeight: CGFloat,
        isFront: Bool
    ) {
        guard isFront, measuredHeight > 0 else { return }
        if let activeCardHeight, abs(activeCardHeight - measuredHeight) <= 0.5 { return }
        frontHeights[look] = measuredHeight
    }
}

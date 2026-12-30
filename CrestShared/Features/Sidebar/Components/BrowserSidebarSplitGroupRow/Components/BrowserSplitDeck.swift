import SwiftUI

/// A split's stacked icons: its tabs' favicons as a small deck, each card
/// tipped and stepped behind the one in front, the tab the window shows in
/// front, which lifts as it comes forward. The sidebar's split row and the
/// bar's split chip draw the same deck.
struct BrowserSplitDeck: View {
    // MARK: - Static Variables

    /// How many cards the deck shows at most.
    static let cardLimit = 3

    /// How large a page's symbol draws of its card, where it has no icon of
    /// its own.
    private static let symbolShare: CGFloat = 0.85

    // MARK: - Variables

    /// The cards, from the back of the deck to its front.
    let members: [TabStateModel]
    /// The tab the window shows of the split, whose bringing forward lifts
    /// its card.
    let focusedID: UUID?
    let favicons: FaviconAssets
    let profileID: UUID
    /// How large each card draws.
    let glyphSize: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Initializers

    /// The cards of the split `groupID` of `members`, back to front, as the
    /// window stacks them while it shows the split, and otherwise its first
    /// tabs.
    static func members(_ members: [TabStateModel], of groupID: UUID, cards: ShownCards?) -> [TabStateModel] {
        guard let cards, cards.splitGroupID == groupID, !cards.focusedDeck.isEmpty else {
            return Array(members.prefix(cardLimit))
        }
        return cards.focusedDeck.compactMap { id in members.first { $0.id == id } }
    }

    // MARK: - Actions - Presentation

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                let isFocused = member.id == focusedID
                let shouldAnimateLift = !reduceMotion
                // Read on the main actor: SwiftUI may build the keyframes on
                // its render thread, where the closure must not reach back.
                let liftHeight = -glyphSize * 0.18

                TabStateFaviconView(tab: member, favicons: favicons, profileID: profileID, size: glyphSize)
                    // A symbol takes its card's size, and not that of the text
                    // beside the deck, which grows with larger text.
                    .font(.system(size: glyphSize * Self.symbolShare))
                    .padding(1)
                    .background { CrestSurfaceLayer(shape: Circle()) }
                    .overlay {
                        Circle()
                            .strokeBorder(Color.primary.opacity(CrestOpacity.border), lineWidth: CrestLayout.hairline)
                    }
                    .scaleEffect(scale(at: index))
                    .rotationEffect(.degrees(rotation(at: index)), anchor: .bottom)
                    .offset(x: horizontalOffset(at: index), y: verticalOffset(at: index))
                    .zIndex(Double(index))
                    .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
                    .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: focusedID)
                    .keyframeAnimator(initialValue: CGFloat.zero, trigger: focusedID) { content, lift in
                        content.offset(y: isFocused && shouldAnimateLift ? lift : 0)
                    } keyframes: { @Sendable _ in
                        CubicKeyframe(liftHeight, duration: CrestMotion.collectionTransition / 2)
                        CubicKeyframe(0, duration: CrestMotion.collectionTransition / 2)
                    }
            }
        }
    }

    // MARK: - Actions - Layout

    private var frontIndex: Int { max(members.count - 1, 0) }

    private func scale(at index: Int) -> CGFloat {
        1 - CGFloat(frontIndex - index) * 0.055
    }

    private func rotation(at index: Int) -> Double {
        Double(index - frontIndex) * 3.5
    }

    private func horizontalOffset(at index: Int) -> CGFloat {
        CGFloat(index) * glyphSize * 0.28
    }

    private func verticalOffset(at index: Int) -> CGFloat {
        CGFloat(frontIndex - index) * glyphSize * 0.045
    }
}

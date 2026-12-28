import SwiftUI

/// What every card of a Space's open tabs is made of: a head, a picture under
/// it, the ground both lie on and the ring around the shown tab's card.
///
/// The picture reaches up behind the head by itself, blurred there, so the
/// card has no edge between the two. A thin veil of the ground lies over that
/// part and keeps the name readable on any page.
///
/// The card takes the height that shows in its list, and its face hangs below
/// that where the next card of a pile covers it, so everything the card
/// answers, and the frame its page zooms out of, ends where the next card
/// starts. The covered part lies in the shade of the next card, so what shows
/// past that card's round corners reads as lying under it, however light the
/// page there is.
struct BrowserTabCardFace<Head: View, Picture: View>: View {
    // MARK: - Variables

    let card: BrowserTabCard
    /// The ring's color.
    let accent: Color
    /// Whether the window shows what the card stands for.
    let isShown: Bool
    /// Whether the pointer rests on the card, or the person picked it among
    /// several.
    var isHighlighted = false
    /// Whether the card is picked, while the sidebar picks: all of it is washed
    /// in the accent, where the shown tab's card wears a ring.
    var isPicked = false
    /// The scheme the head takes from its page, or nil to follow the Space.
    var headScheme: ColorScheme?
    /// What a tap on the picture does, or nil for a picture of a card, which
    /// answers nothing.
    var open: (() -> Void)?
    @ViewBuilder let head: Head
    @ViewBuilder let picture: Picture

    @Environment(\.colorScheme) private var spaceScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scheme: ColorScheme { headScheme ?? spaceScheme }
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: card.cornerRadius, style: .continuous)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(spacing: 0) {
            head
                .frame(maxWidth: .infinity)
                .frame(height: card.headHeight)
                .contentShape(.rect)
            // The head already says what the card is and what a tap on it
            // does.
            if let open {
                Button(action: open) { Color.clear.contentShape(.rect) }
                    .buttonStyle(.plain)
                    .accessibilityHidden(true)
            } else {
                Color.clear
            }
        }
        .frame(height: card.shownHeight, alignment: .top)
        // A card's ink is that of its own ground, never the Space's.
        .foregroundStyle(.primary)
        .environment(\.spaceChromeForeground, nil)
        .background(alignment: .top) { face }
        .overlay(alignment: .top) { ring }
        .environment(\.colorScheme, scheme)
        .contentShape(.rect)
        .animation(CrestMotion.contentReveal.unlessReducingMotion(reduceMotion), value: scheme)
    }

    /// The ground with the picture on it. Its shadow falls from the ground
    /// alone, so nothing the card holds casts one of its own.
    private var face: some View {
        shape
            .fill(BrowserTabCard.ground(in: scheme))
            .overlay(alignment: .bottom) {
                picture
                    .frame(height: card.pictureSize.height, alignment: .top)
                    .frame(maxWidth: .infinity)
                    .environment(\.colorScheme, spaceScheme)
            }
            .overlay(alignment: .top) { veil }
            .clipShape(shape)
            .background { shape.fill(BrowserTabCard.ground(in: scheme)).crestElevation(.card) }
            .overlay { shape.fill(.primary.opacity(isHighlighted ? CrestOpacity.hover : 0)) }
            .overlay { shape.fill(accent.opacity(isPicked ? CrestOpacity.selectedPinTint : 0)) }
            .overlay { shade }
            .overlay {
                shape.strokeBorder(.primary.opacity(CrestOpacity.border), lineWidth: CrestLayout.hairline)
            }
            .frame(height: card.faceHeight)
            .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isHighlighted)
            .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: isPicked)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The shade the next card of a pile casts on this one: it starts a little
    /// above that card and is whole beside its corners.
    private var shade: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [.clear, .black.opacity(CrestOpacity.cardPileShade)], startPoint: .top, endPoint: .bottom
            )
            .frame(height: BrowserTabCard.shadeReach)
            Color.black.opacity(CrestOpacity.cardPileShade)
        }
        .padding(.top, max(card.shownHeight - BrowserTabCard.shadeReach + BrowserTabCard.shadeOverlap, 0))
        .clipShape(shape)
        .opacity(card.isCovered ? 1 : 0)
    }

    /// The ground over the head's part of the picture, gone where the page is
    /// sharp.
    private var veil: some View {
        let ground = BrowserTabCard.ground(in: scheme)
        return LinearGradient(
            colors: [ground.opacity(BrowserTabCard.veilOpacity), ground.opacity(0)], startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: card.headHeight + BrowserTabCard.headFade)
    }

    /// The ring around the shown tab's card. It comes and goes in place, so
    /// nothing travels from one card to the next. Where the next card of a pile
    /// covers this one, the ring fades out beside that card's corners, so it
    /// never runs down the sides of the cards on top.
    private var ring: some View {
        RoundedRectangle(cornerRadius: card.cornerRadius + BrowserTabCard.ringWidth, style: .continuous)
            .strokeBorder(accent, lineWidth: BrowserTabCard.ringWidth)
            .padding(-BrowserTabCard.ringWidth)
            .frame(height: card.faceHeight)
            .mask(alignment: .top) { ringReach }
            .opacity(isShown ? 1 : 0)
            .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: isShown)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The part of the ring that shows: all of it, or down to the next card.
    private var ringReach: some View {
        VStack(spacing: 0) {
            Color.black
                .frame(height: card.shownHeight + BrowserTabCard.ringWidth)
            if card.isCovered {
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: card.cornerRadius / 2)
            } else {
                Color.black.frame(height: BrowserTabCard.ringWidth)
            }
        }
        .padding(.horizontal, -BrowserTabCard.ringWidth)
        .padding(.top, -BrowserTabCard.ringWidth)
    }
}

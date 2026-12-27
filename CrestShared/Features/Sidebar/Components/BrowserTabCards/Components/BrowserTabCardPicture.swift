import SwiftUI

/// A tab's page as a card draws it: the last picture Crest took of it, cut
/// from the top, or the tab's icon on a quiet ground while there is none.
///
/// Under a head, the page goes on behind it: its top drawn out and blurred,
/// so its colors run up to the card's edge and nothing of the page is hidden.
///
/// The window's pictures say whether there is one to draw, as for a private
/// tab that was not shown since Crest opened. A Space that locks stays laid
/// out under its lock, so a card lets go of the picture it has then.
struct BrowserTabCardPicture: View {
    // MARK: - Types

    /// What a picture is asked for again after: another tab, a newer picture
    /// of it, a card of another width, or a Space that locks or unlocks.
    private struct Request: Equatable {
        let tabID: UUID
        let takenAt: Date?
        let width: CGFloat
        let isLocked: Bool
    }

    // MARK: - Static Variables

    /// How long after it was taken a picture still belongs to a page on its
    /// way into its card.
    private static let freshness: TimeInterval = 1

    /// How far a page reaches past its card's trailing edge. The last pixels of
    /// a picture can be blank where the page's width fell between two, which
    /// would draw a light line down the card.
    private static let trailingOverhang: CGFloat = 2

    /// How much of the page's top the part behind a head is drawn from. A site's
    /// own header is about as tall, so its color goes on, not what follows it.
    private static let headSample: CGFloat = 12
    /// How soft the page is behind a head.
    private static let headBlur: CGFloat = 14
    /// How far the blurred part reaches past what shows of it, so its own soft
    /// edges stay out of sight, and two pages side by side run into each other.
    private static let blurReach: CGFloat = 28

    // MARK: - Variables

    let tab: TabStateModel
    let context: BrowserSidebarListContext
    let size: CGSize
    var iconSize = BrowserTabCard.blankIconSize
    /// The height of the head over the picture, which the page goes on behind,
    /// or 0 for a picture that stands alone.
    var headHeight: CGFloat = 0
    /// Whether another page stands before this one under the same head. What
    /// lies behind the head then runs softly from that page's into this one's.
    var followsPage = false
    /// Whether the top of the page is dark, for the head above the picture to
    /// match, or nil while there is no picture.
    var topIsDark: Binding<Bool?> = .constant(nil)

    @Environment(\.browserTabPictures) private var pictures
    @Environment(\.browserSpaceContentIsLocked) private var isLocked
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The last picture that arrived, which stays until the next one is ready.
    @State private var arrived: BrowserTabPictureImage?

    // MARK: - Actions - Presentation

    var body: some View {
        let shown = isLocked ? nil : pictures?.readyPicture(for: tab.id, width: size.width) ?? arrived
        ZStack(alignment: .top) {
            blank
            if let shown {
                page(shown)
                    .clipped()
                    .overlay(alignment: .top) {
                        if headHeight > 0 { headPage(shown) }
                    }
                    .id(shown.takenAt)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .animation(reveal(shown), value: shown?.takenAt)
        .task(id: request) { await load() }
        .accessibilityHidden(true)
    }

    /// How `picture` takes the card's face: at once where it was only just
    /// taken, as the page itself is still shrinking into the card then, and
    /// fading in where it was read from the device.
    private func reveal(_ picture: BrowserTabPictureImage?) -> Animation? {
        if let picture, -picture.takenAt.timeIntervalSinceNow < Self.freshness { return nil }
        return CrestMotion.contentReveal.unlessReducingMotion(reduceMotion)
    }

    /// The card's face without a picture. It reads as the tab's own row does,
    /// a site's icon first.
    private var blank: some View {
        Rectangle()
            .fill(.primary.opacity(CrestOpacity.hover))
            .padding(.top, -headHeight)
            .overlay {
                TabStateFaviconView(
                    tab: tab, favicons: context.favicons, profileID: context.profileID, size: iconSize
                )
                .font(.system(size: iconSize * 0.8))
                .foregroundStyle(.secondary)
            }
    }

    /// The page, as wide as the card, or wider where it is too short to fill
    /// the card's height. The card then shows where its lines begin.
    private func page(_ picture: BrowserTabPictureImage) -> some View {
        let width = max(size.width + Self.trailingOverhang, size.height / max(picture.aspectRatio, 0.01))
        return Image(decorative: picture.image, scale: 1)
            .resizable()
            .frame(width: width, height: width * picture.aspectRatio)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// The page behind the head, and a little below it, where the blur clears.
    private func headPage(_ picture: BrowserTabPictureImage) -> some View {
        let width = size.width + 2 * Self.blurReach
        let top = Image(decorative: picture.image, scale: 1)
            .resizable()
            .frame(width: width, height: width * picture.aspectRatio)
        let (above, below) = (headHeight + Self.blurReach, BrowserTabCard.headFade + Self.blurReach)
        // The strip runs on under the page's own top, so the two never leave a
        // gap where the head ends.
        return ZStack(alignment: .top) {
            top
                .frame(height: Self.headSample, alignment: .top)
                .clipped()
                .scaleEffect(y: (above + below) / Self.headSample)
                .frame(height: above + below)
            top
                .frame(height: below, alignment: .top)
                .clipped()
                .padding(.top, above)
        }
        .blur(radius: Self.headBlur)
        .mask(alignment: .top) {
            VStack(spacing: 0) {
                Color.black.frame(height: above)
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: BrowserTabCard.headFade)
            }
        }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(
                    colors: [followsPage ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing
                )
                .frame(width: Self.blurReach)
                Color.black
            }
        }
        .frame(width: size.width, height: 0, alignment: .top)
        .offset(y: -above)
    }

    // MARK: - Actions - Loading

    private var request: Request {
        Request(
            tabID: tab.id, takenAt: pictures?.pictures[tab.id]?.takenAt, width: size.width, isLocked: isLocked)
    }

    private func load() async {
        let picture = isLocked ? nil : await pictures?.picture(for: tab.id, width: size.width)
        guard !Task.isCancelled else { return }
        arrived = picture
        topIsDark.wrappedValue = picture?.topIsDark
    }
}

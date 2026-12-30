import SwiftUI

/// Brings the icon of the site a tab peeks at over the tab's own. The peeked
/// site's icon rises out from behind, comes forward, and settles in front as
/// the tab's own moves down and back; closing the Peek plays it in reverse.
///
/// Both icons are posed from the Peek's own spring; each shell plays the poses
/// the way it plays the Peek's card.
struct BrowserTabPeekIcon: ViewModifier {
    // MARK: - Variables

    /// The size the tab's favicon is drawn at.
    let size: CGFloat

    @Environment(\.tabFaviconPeek) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Body

    @ViewBuilder
    func body(content: Content) -> some View {
        if let look {
            BrowserPlatformTabPeekStage(
                look: look, size: size, reduceMotion: reduceMotion, own: content,
                card: BrowserTabPeekCard(peek: look.peek, tint: look.tint, size: size)
            )
            .frame(width: size, height: size)
            .allowsHitTesting(false)
        } else {
            content
        }
    }
}

/// The peeked site's icon on a small card of its own. Until the icon is known
/// a soft glow in the Space's color stands in for it, and the icon comes up
/// through the glow as it fades into the card.
private struct BrowserTabPeekCard: View {
    // MARK: - Static Variables

    private static let blur: CGFloat = 2

    // MARK: - Variables

    let peek: BrowserTabPeek
    /// The Space's color, which the glow takes.
    let tint: Color
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserSpaceContentIsLocked) private var isLocked
    /// The icon last drawn, which stays until the next can be.
    @State private var picture: Image?

    private var iconSize: CGFloat { size * DesignTabPeekPose.iconShare }

    private var request: BrowserFaviconRenderRequest? {
        peek.icon.map {
            BrowserTabFaviconSubject(peek: peek.requestID, peekedIcon: $0).renderRequest(
                profileID: nil, maximumPixelSize: TabFaviconMetrics.maximumDecodedPixelSize(for: iconSize),
                isUnlocked: !isLocked)
        }
    }

    /// The icon as another row already drew it.
    private var cachedPicture: Image? {
        request.flatMap(BrowserFaviconRenderLoader.cachedImage(for:)).map {
            Image(decorative: $0, scale: TabFaviconMetrics.renderedImageScale)
        }
    }

    // MARK: - Body

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * DesignTabPeekPose.cornerShare, style: .continuous)
        let picture = self.picture ?? cachedPicture
        let isWaiting = picture == nil && !peek.lacksIcon
        ZStack {
            shape.fill(CrestBrandTheme.surface)
            shape.fill(glow).opacity(isWaiting ? 1 : 0)
            if let picture {
                picture
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: TabFaviconMetrics.cornerRadius(for: iconSize)))
                    .frame(width: iconSize, height: iconSize)
                    .transition(arrival)
            } else if peek.lacksIcon {
                Image(systemName: "globe")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
                    .padding(size * 0.14)
                    .transition(arrival)
            }
        }
        .frame(width: size, height: size)
        .overlay { shape.strokeBorder(.primary.opacity(0.14), lineWidth: 0.75) }
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 1.2, y: 0.6)
        .animation(CrestMotion.contentReveal, value: isWaiting)
        .task(id: peek.icon?.identity) {
            // A sharper icon takes the place of the one shown only once it can
            // be drawn, so the card never empties between them.
            guard let request, let image = await BrowserFaviconRenderLoader.decode(request) else { return }
            self.picture = Image(decorative: image, scale: TabFaviconMetrics.renderedImageScale)
        }
        .accessibilityHidden(true)
    }

    private var arrival: AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: CrestMotion.entranceScale))
                .combined(with: .modifier(active: BrowserTabPeekHaze(radius: Self.blur), identity: .init(radius: 0)))
    }

    private var glow: some ShapeStyle {
        RadialGradient(
            colors: [tint.opacity(0.12), tint.opacity(0.5)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0,
            endRadius: size * 0.8)
    }
}

/// The haze an icon comes out of.
private struct BrowserTabPeekHaze: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View { content.blur(radius: radius) }
}

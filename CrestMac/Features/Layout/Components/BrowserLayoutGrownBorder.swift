import SwiftUI

/// The window's border along the page's top, grown down over the page: the
/// window's own ground, lined up with the ground around it, down to where the
/// page's edge shows for now, with the corners, the line and the shadow each
/// page has there.
struct BrowserLayoutGrownBorder: View {
    // MARK: - Types

    /// What the window's ground is drawn by, and the sides the bar runs over,
    /// past which the page starts.
    struct Ground {
        let scheme: ColorScheme
        let leadingSide: CGFloat
        let trailingSide: CGFloat
    }

    // MARK: - Static Variables

    /// How far down a page's edge its corner reaches, for each point of its
    /// radius: a continuous corner starts before a round one.
    private static let cornerReach: CGFloat = 1.6
    /// How tall the pages' edges are drawn, for each point of that reach, so
    /// none of their lower corners shows.
    private static let edgeReach: CGFloat = 4

    // MARK: - Variables

    /// How much of the bar is out, and how deep all of it stands.
    let share: CGFloat
    let depth: CGFloat
    let model: BrowserRootModel
    let ground: Ground

    @Environment(\.browserWindowCornerRadius) private var windowCornerRadius
    @Environment(\.layoutDirection) private var layoutDirection

    private var appearance: BrowserChromeAppearance { .device(windowCornerRadius: windowCornerRadius) }

    // MARK: - Actions - Presentation

    var body: some View {
        let appearance = appearance
        let radius = appearance.pageCornerRadius
        let insets = appearance.pageInsets(docked: model.sidebarDocksBesidePage, direction: layoutDirection)
        let edge = insets.top + (depth - insets.top) * share
        let height = edge + radius * Self.cornerReach
        GeometryReader { proxy in
            let leading = insets.leading + ground.leadingSide
            let cards = model.pageCards(in: proxy.size.width - leading - insets.trailing - ground.trailingSide)
            ZStack(alignment: .topLeading) {
                backdrop(in: proxy)
                    .frame(width: proxy.size.width, height: height, alignment: .topLeading)
                    .clipShape(
                        BrowserLayoutPageCut(edge: edge, leading: leading, widths: cards.map(\.width), radius: radius),
                        style: FillStyle(eoFill: true))
                if !appearance.borderless {
                    pageEdges(cards, radius: radius)
                        .padding(.leading, leading)
                        .padding(.top, edge)
                }
            }
            .frame(width: proxy.size.width, height: height, alignment: .topLeading)
            .clipped()
        }
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The window's ground as the window draws it behind everything, standing
    /// where it does there.
    private func backdrop(in proxy: GeometryProxy) -> some View {
        let window = model.chrome.windowSize
        let place = BrowserChromeAppearance.placementFrame(
            for: proxy.frame(in: .global), in: window.width, direction: layoutDirection)
        return SpaceBackdropBlend(spaces: model.browser.availableSpaces, selectedSpace: model.browser.shownSpace) {
            BrowserWindowAtmosphere(space: $0)
        }
        .environment(\.colorScheme, ground.scheme)
        .frame(width: window.width, height: window.height)
        .offset(x: -place.minX, y: -place.minY)
    }

    /// The line, the shadow and, in a Split View, the ring of each page along
    /// its edge.
    private func pageEdges(_ cards: [BrowserPageCard], radius: CGFloat) -> some View {
        HStack(spacing: BrowserSplitLayoutMetrics.interCardGap) {
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.black.opacity(CrestOpacity.border), lineWidth: 0.5)
                    .background { CrestLiftedSurfaceShadow(cornerRadius: radius, elevation: .page) }
                    .overlay {
                        if let accent = card.accent {
                            BrowserSplitCardFocusIndicator(isFocused: true, accent: accent, cornerRadius: radius)
                        }
                    }
                    .frame(width: card.width, height: radius * Self.cornerReach * Self.edgeReach)
            }
        }
    }
}

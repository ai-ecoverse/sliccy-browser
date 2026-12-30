import SwiftUI

/// The Widgets piece across a bar or a side's button row, or down a rail:
/// the small form of the widget in front of the deck, which opens that
/// widget's card in a flyout, where a wide side shows the deck itself.
///
/// Across a row, what plays is a field-tall capsule of the artwork, the
/// title and play or pause. Taking both rows of a two-row bar, the piece is
/// a card of the widget: its artwork or symbol, its title, what plays it,
/// and its controls, with a chevron to the next widget. Anywhere else the
/// piece is a button's cell: the update's symbol with an accent dot, or what
/// plays. The editor draws the piece with what it shows now, or with a
/// sample while it shows nothing.
struct BrowserLayoutWidgetPiece: View {
    // MARK: - Static Variables

    /// The artwork's size in the capsule, which stands it as far in from the
    /// capsule's edges as a button stands in its cell.
    private static let artworkSize = BrowserLayoutPlan.fieldHeight - 2 * capsuleInset
    private static let capsuleInset: CGFloat = 4
    /// The card's width in its flyout: as wide as the card a sidebar of the
    /// usual width shows.
    private static let cardWidth = BrowserChromeLayout.sidebarIdealWidth - 2 * BrowserSidebarMetrics.layerInset
    private static let dotDiameter: CGFloat = 7
    /// How far the two-row card holds its artwork in from its edges.
    private static let cardInset: CGFloat = 5
    /// The two-row card's artwork, as tall as the card holds it.
    private static let cardArtworkSize = BrowserLayoutPlan.spanningHeight - 2 * cardInset
    /// The two-row card's controls.
    private static let cardControlSize = CGSize(width: 26, height: 24)

    /// The controls the piece shows with no card to take them from.
    private static let sampleTransport: [SidebarWidgetAction] = [.previousTrack, .play, .nextTrack]

    // MARK: - Variables

    let kind: LayoutPieceKind
    let form: BrowserLayoutPieceForm
    /// The card in front of the deck, the editor's sample while it shows
    /// nothing.
    let card: SidebarWidgetCard?
    let tabs: BrowserSidebarWidgetTabs
    let controlSize: CGSize
    /// Whether the piece takes both rows of a two-row bar.
    var spansRows = false

    @Environment(\.browserSidebarWidgets) private var widgets
    @Environment(\.browserApplicationIcon) private var applicationIcon
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsCard = false
    /// Where the piece stands, which its card opens from toward the
    /// window's free room.
    @State private var opening = BrowserLayoutAnchor()

    private var media: NowPlayingWidgetCard? { card?.media }
    private var source: BrowserSidebarWidgetSource { tabs.source(of: widgets) }

    private var capsuleShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserChromeLayout.addressCornerRadius, style: .continuous)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if form.isAcross, spansRows {
                spanningCard
            } else if form.isAcross, media != nil {
                capsule
            } else {
                cell
            }
        }
        // The card goes with the widget, as the deck's does.
        .onChange(of: card == nil) { _, isGone in
            if isGone { showsCard = false }
        }
    }

    /// Now Playing across a row: what plays, which shows its tab, and play
    /// or pause.
    private var capsule: some View {
        HStack(spacing: CrestSpacing.small) {
            Button {
                perform(.showTab)
            } label: {
                HStack(spacing: CrestSpacing.small) {
                    artwork(size: Self.artworkSize)
                    Text(verbatim: media?.shortTitle ?? name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(Text(verbatim: media?.ownerTitle ?? name))
            playback
        }
        .padding(.leading, Self.capsuleInset)
        .padding(.trailing, Self.capsuleInset / 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { CrestSurfaceLayer(shape: capsuleShape) }
        .overlay { capsuleShape.strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(name))
    }

    /// The widget across both rows of a bar: what plays, with its controls,
    /// which shows its tab; or another widget, which opens its card.
    private var spanningCard: some View {
        HStack(spacing: CrestSpacing.small) {
            if media != nil {
                Button {
                    perform(.showTab)
                } label: {
                    cardFace
                }
                .buttonStyle(.plain)
                .help(Text(verbatim: media?.ownerTitle ?? name))
            } else {
                Button {
                    showsCard.toggle()
                } label: {
                    cardFace
                }
                .buttonStyle(.plain)
                .help(Text(name))
                .background { BrowserLayoutAnchorHost(anchor: opening) }
                .crestPopover(isPresented: $showsCard, arrowEdge: opening.openingEdge) { flyout }
            }
            if media != nil {
                VStack(alignment: .trailing, spacing: 0) {
                    nextWidget
                    Spacer(minLength: 0)
                }
            } else {
                nextWidget
            }
        }
        .padding(Self.cardInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { CrestSurfaceLayer(shape: cardShape) }
        .overlay { cardShape.strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(name))
    }

    /// The card's second line: who plays it, or the update's version.
    private var detail: String? {
        if let media { return media.detail ?? media.ownerTitle }
        return card?.update?.version.map { String(localized: "Version \($0)") }
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserChromeLayout.addressCornerRadius + Self.cardInset, style: .continuous)
    }

    /// The card's artwork or symbol, its title, what plays it, and what
    /// plays' controls.
    private var cardFace: some View {
        HStack(spacing: CrestSpacing.small) {
            if media != nil {
                artwork(size: Self.cardArtworkSize)
            } else if card?.update != nil, let applicationIcon {
                applicationIcon
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.cardArtworkSize, height: Self.cardArtworkSize)
                    .accessibilityHidden(true)
            } else {
                CrestIconTile(
                    systemImage: card?.kind.symbol ?? kind.symbol, color: CrestBrandTheme.accent,
                    size: Self.cardArtworkSize, symbolSize: Self.cardArtworkSize * 0.42
                )
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: card?.title ?? name)
                    .font(.callout.weight(.semibold))
                if let detail {
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if media != nil || card == nil {
                    controls
                } else if let card, let step = card.update?.mainAction {
                    BrowserSidebarWidgetStepButton(card: card, step: step, source: source)
                }
            }
            .lineLimit(1)
            .padding(.vertical, 2)
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    /// The previous track, play or pause, and the next track, each where
    /// what plays offers it, and all three in the editor's sample. They run
    /// from left to right whichever way the interface reads.
    private var controls: some View {
        HStack(spacing: 2) {
            ForEach(media?.transport ?? Self.sampleTransport, id: \.transportPlace) { action in
                control(action, controlSize: Self.cardControlSize)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func control(_ action: SidebarWidgetAction, controlSize: CGSize) -> some View {
        Button {
            perform(action)
        } label: {
            Image(systemName: action.symbol)
                .contentTransition(.symbolEffect(.replace))
                .animation(CrestMotion.press.unlessReducingMotion(reduceMotion), value: action)
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: controlSize))
        .accessibilityLabel(Text(action.accessibilityLabel))
        .help(Text(action.help))
    }

    private func perform(_ action: SidebarWidgetAction) {
        if let card { source.perform(action, on: card) }
    }

    /// Turns the card to the next widget, while there is more than one.
    @ViewBuilder private var nextWidget: some View {
        if let widgets, widgets.deck.cards.count > 1,
            let next = BrowserSidebarWidgetCarouselDirection.next.adjacentID(in: widgets.deck)
        {
            Button {
                withAnimation(CrestMotion.press.unlessReducingMotion(reduceMotion)) { widgets.select(next) }
            } label: {
                Image(systemName: "chevron.forward")
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: Self.cardControlSize))
            .accessibilityLabel(Text("Next Widget"))
            .help(Text("Next Widget"))
        }
    }

    /// What the front widget is called, or the piece's name with none.
    private var name: String {
        String(localized: card?.kind.title ?? kind.title)
    }

    /// Play or pause, as the card offers it, or play in the editor's sample.
    @ViewBuilder private var playback: some View {
        if let action = card == nil ? .play : media?.playback {
            control(action, controlSize: CGSize(width: Self.artworkSize, height: Self.artworkSize))
        }
    }

    /// A button's cell that opens the widget's card.
    private var cell: some View {
        Button {
            showsCard.toggle()
        } label: {
            cellFace
                .overlay(alignment: .topTrailing) {
                    if card?.update != nil {
                        Circle()
                            .fill(CrestBrandTheme.accent)
                            .frame(width: Self.dotDiameter, height: Self.dotDiameter)
                            .offset(x: Self.dotDiameter / 2, y: -Self.dotDiameter / 3)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: controlSize))
        .help(Text(name))
        .accessibilityLabel(Text(name))
        .background { BrowserLayoutAnchorHost(anchor: opening) }
        .crestPopover(isPresented: $showsCard, arrowEdge: opening.openingEdge) { flyout }
    }

    /// What plays, as its artwork, or the widget's symbol.
    @ViewBuilder private var cellFace: some View {
        if card.flatMap(source.artwork) != nil {
            artwork(size: controlSize.height - 2 * Self.capsuleInset)
        } else {
            Image(systemName: card?.kind.symbol ?? kind.symbol)
        }
    }

    /// The card the widget shows down a wide side.
    @ViewBuilder private var flyout: some View {
        if let card {
            BrowserSidebarWidgetCardContent(card: card, source: source)
                .padding(CrestSpacing.medium)
                .frame(width: Self.cardWidth)
        }
    }

    /// What plays as its artwork, or the placeholder its card shows.
    @ViewBuilder private func artwork(size: CGFloat) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: BrowserSidebarWidgetDeckStyle.artworkCornerRadius, style: .continuous)
        if let image = card.flatMap(source.artwork) {
            image
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(shape)
                .accessibilityHidden(true)
        } else {
            BrowserSidebarWidgetArtworkPlaceholder(size: size)
        }
    }
}

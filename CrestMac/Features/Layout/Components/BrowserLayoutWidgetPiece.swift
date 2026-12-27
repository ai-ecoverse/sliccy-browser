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

    // MARK: - Variables

    let kind: LayoutPieceKind
    let form: BrowserLayoutPieceForm
    /// The widget in front of the deck, the editor's sample while it shows
    /// nothing.
    let instance: BrowserSidebarWidgetInstance?
    let tabs: BrowserSidebarWidgetTabs
    let controlSize: CGSize
    /// Whether the piece takes both rows of a two-row bar.
    var spansRows = false

    @Environment(\.browserSidebarWidgetRuntime) private var runtime
    @Environment(\.browserApplicationIcon) private var applicationIcon
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsCard = false
    /// Where the piece stands, which its card opens from toward the
    /// window's free room.
    @State private var opening = BrowserLayoutAnchor()

    private var session: BrowserMediaSessionSnapshot? {
        guard case .nowPlaying(let session) = instance?.presentation else { return nil }
        return session
    }

    private var capsuleShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserChromeLayout.addressCornerRadius, style: .continuous)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if form.isAcross, spansRows {
                spanningCard
            } else if form.isAcross, session != nil {
                capsule
            } else {
                cell
            }
        }
        // The card goes with the widget, as the deck's does.
        .onChange(of: instance == nil) { _, isGone in
            if isGone { showsCard = false }
        }
    }

    /// Now Playing across a row: what plays, which shows its tab, and play
    /// or pause.
    private var capsule: some View {
        HStack(spacing: CrestSpacing.small) {
            Button {
                if let session { tabs.activate(session.owner) }
            } label: {
                HStack(spacing: CrestSpacing.small) {
                    artwork(size: Self.artworkSize)
                    (session.map { Text($0.displayTitle) } ?? Text(name))
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(session.map { Text($0.ownerDisplayTitle) } ?? Text(name))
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
            if session != nil {
                Button {
                    if let session { tabs.activate(session.owner) }
                } label: {
                    cardFace
                }
                .buttonStyle(.plain)
                .help(session.map { Text($0.ownerDisplayTitle) } ?? Text(name))
            } else {
                Button {
                    showsCard.toggle()
                } label: {
                    cardFace
                }
                .buttonStyle(.plain)
                .help(Text(name))
                .background { BrowserLayoutAnchorHost(anchor: opening) }
                .crestPopover(isPresented: $showsCard, arrowEdge: opening.openingEdge) { card }
            }
            if session != nil {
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
        switch instance?.presentation {
        case .nowPlaying(let session): session.secondaryMetadata ?? session.ownerDisplayTitle
        case .softwareUpdate(let update): update.version.map { String(localized: "Version \($0)") }
        case nil: nil
        }
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserChromeLayout.addressCornerRadius + Self.cardInset, style: .continuous)
    }

    /// The card's artwork or symbol, its title, what plays it, and what
    /// plays' controls.
    private var cardFace: some View {
        HStack(spacing: CrestSpacing.small) {
            if session != nil {
                artwork(size: Self.cardArtworkSize)
            } else if case .softwareUpdate = instance?.presentation, let applicationIcon {
                applicationIcon
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.cardArtworkSize, height: Self.cardArtworkSize)
                    .accessibilityHidden(true)
            } else {
                CrestIconTile(
                    systemImage: instance?.presentation.symbol ?? kind.symbol, color: CrestBrandTheme.accent,
                    size: Self.cardArtworkSize, symbolSize: Self.cardArtworkSize * 0.42
                )
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: instance?.faceTitle ?? name)
                    .font(.callout.weight(.semibold))
                if let detail {
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if session != nil || instance == nil {
                    controls
                } else if let step = instance?.updateStep, let button = step.cardButton, let instance {
                    Button {
                        runtime?.perform(step, on: instance.id)
                    } label: {
                        Text(button.title)
                    }
                    .buttonStyle(.crestPrimary)
                    .controlSize(.small)
                    .fixedSize()
                    .accessibilityLabel(Text(button.accessibilityLabel ?? button.title))
                    .help(Text(button.accessibilityLabel ?? button.title))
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
            control(.previousTrack, symbol: "backward.fill", label: "Previous")
            playback(controlSize: Self.cardControlSize)
            control(.nextTrack, symbol: "forward.fill", label: "Next")
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private func control(_ action: BrowserSidebarWidgetAction, symbol: String, label: LocalizedStringKey) -> some View {
        if instance == nil || instance?.availableActions.contains(action) == true {
            Button {
                if let instance { runtime?.perform(action, on: instance.id) }
            } label: {
                Image(systemName: symbol)
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: Self.cardControlSize))
            .accessibilityLabel(Text(label))
            .help(Text(label))
        }
    }

    /// Turns the card to the next widget, while there is more than one.
    @ViewBuilder private var nextWidget: some View {
        let instances = runtime?.instances(capabilities: BrowserSidebarWidgetTabs.capabilities) ?? []
        if instances.count > 1, let instance, let index = instances.firstIndex(where: { $0.id == instance.id }) {
            Button {
                let next = instances[(index + 1) % instances.count]
                withAnimation(CrestMotion.press.unlessReducingMotion(reduceMotion)) {
                    runtime?.selectCarouselInstance(next.id, visibleInstances: instances)
                }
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
        instance?.presentation.title ?? String(localized: kind.title)
    }

    /// Play or pause, as the card offers it, or play in the editor's sample.
    private var playback: some View {
        playback(controlSize: CGSize(width: Self.artworkSize, height: Self.artworkSize))
    }

    @ViewBuilder private func playback(controlSize: CGSize) -> some View {
        let isPlaying = session?.playbackState == .playing && instance?.availableActions.contains(.pause) == true
        let action: BrowserSidebarWidgetAction = isPlaying ? .pause : .play
        if instance == nil || instance?.availableActions.contains(action) == true {
            Button {
                if let instance { runtime?.perform(action, on: instance.id) }
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .animation(CrestMotion.press.unlessReducingMotion(reduceMotion), value: isPlaying)
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: controlSize))
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            .help(isPlaying ? "Pause" : "Play")
        }
    }

    /// A button's cell that opens the widget's card.
    private var cell: some View {
        Button {
            showsCard.toggle()
        } label: {
            cellFace
                .overlay(alignment: .topTrailing) {
                    if case .softwareUpdate = instance?.presentation {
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
        .crestPopover(isPresented: $showsCard, arrowEdge: opening.openingEdge) { card }
    }

    /// What plays, as its artwork, or the widget's symbol.
    @ViewBuilder private var cellFace: some View {
        if session?.artworkData != nil {
            artwork(size: controlSize.height - 2 * Self.capsuleInset)
        } else {
            Image(systemName: instance?.presentation.symbol ?? kind.symbol)
        }
    }

    /// The card the widget shows down a wide side.
    @ViewBuilder private var card: some View {
        if let instance {
            BrowserSidebarWidgetCardContent(
                instance: instance,
                perform: { action, id in runtime?.perform(action, on: id) },
                activateMediaSession: tabs.activate,
                ownerFaviconData: tabs.faviconData
            )
            .padding(CrestSpacing.medium)
            .frame(width: Self.cardWidth)
        }
    }

    /// What plays as its artwork, or the placeholder its card shows.
    @ViewBuilder private func artwork(size: CGFloat) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: BrowserSidebarWidgetDeckStyle.artworkCornerRadius, style: .continuous)
        if let data = session?.artworkData, let image = BrowserSidebarWidgetArtwork.image(from: data) {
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

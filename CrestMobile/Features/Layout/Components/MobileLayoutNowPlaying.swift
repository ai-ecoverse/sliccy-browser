import SwiftUI

/// Now Playing in a wide window's layout: the sidebar's own deck on a line of
/// a side, a short capsule in a bar, or its artwork where a button fits, which
/// opens the card. The editor shows its name while nothing plays.
struct MobileLayoutNowPlaying: View {
    // MARK: - Static Variables

    /// How wide its capsule stands in a bar.
    static let fullWidth: CGFloat = 176
    private static let artworkSize: CGFloat = 28
    private static let playSize = CGSize(width: 36, height: CrestLayout.minimumHitTarget)
    private static let cardWidth = BrowserChromeLayout.sidebarIdealWidth

    // MARK: - Variables

    let piece: LayoutPiece
    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    @Environment(\.browserSidebarWidgets) private var widgets
    @State private var showsCard = false

    private var card: SidebarWidgetCard? {
        Self.card(of: widgets, isPrivateBrowsing: context.browser.isPrivateBrowsing)
    }

    private var source: BrowserSidebarWidgetSource {
        BrowserSidebarWidgetSource(widgets: widgets, showTab: context.showMedia, faviconData: context.faviconData)
    }

    var body: some View {
        switch form {
        case .line:
            if card == nil, context.isArranging {
                MobileLayoutStandIn(piece: piece)
                    .fixedSize(horizontal: false, vertical: true)
            } else if BrowserSidebarWidgetHost.isShown(
                sidebarIsPresented: true, isPrivateBrowsing: context.browser.isPrivateBrowsing)
            {
                BrowserSidebarWidgetHost(showTab: context.showMedia, faviconData: context.faviconData)
            }
        case .row, .bar:
            MobileLayoutFoldingPiece(fullWidth: Self.fullWidth) {
                capsule
            } folded: {
                button.modifier(MobileLayoutRunGlass())
            }
        case .rail:
            if card != nil || context.isArranging { button }
        case .column, .menu:
            EmptyView()
        }
    }

    // MARK: - Actions - Finding

    /// What the window shows as playing: the first of the deck, and nothing in
    /// a private window.
    static func card(of widgets: BrowserSidebarWidgets?, isPrivateBrowsing: Bool) -> SidebarWidgetCard? {
        BrowserSidebarWidgetHost.isShown(sidebarIsPresented: true, isPrivateBrowsing: isPrivateBrowsing)
            ? widgets?.deck.cards.first : nil
    }

    // MARK: - Actions - Drawing

    /// What plays, which shows its tab, and play or pause.
    private var capsule: some View {
        HStack(spacing: 0) {
            Button {
                if let card { source.perform(.showTab, on: card) }
            } label: {
                HStack(spacing: CrestSpacing.small) {
                    artwork
                    title
                        .font(CrestTypography.controlTitle)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, CrestSpacing.small)
                .frame(height: MobileLayoutButtonLook.size.height)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            playback
        }
        .modifier(MobileLayoutRunGlass())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Now Playing")
    }

    /// The artwork alone, which opens the card with everything it can do.
    private var button: some View {
        Button {
            showsCard = card != nil
        } label: {
            artwork
        }
        .modifier(MobileLayoutButtonLook(form: .bar))
        .accessibilityLabel("Now Playing")
        .crestPopover(isPresented: $showsCard, arrowEdge: .top) {
            if let card {
                BrowserSidebarWidgetCardContent(card: card, source: source)
                    .padding(CrestSpacing.medium)
                    .frame(width: Self.cardWidth)
            }
        }
        .onChange(of: card == nil) { _, isGone in if isGone { showsCard = false } }
    }

    private var title: Text {
        (card?.media?.shortTitle).map { Text(verbatim: $0) } ?? Text("Now Playing")
    }

    @ViewBuilder private var playback: some View {
        if let card, let media = card.media {
            let action = media.playback ?? .play
            Button {
                source.perform(action, on: card)
            } label: {
                Label {
                    Text(action.title)
                } icon: {
                    Image(systemName: action.symbol)
                }
            }
            .labelStyle(.iconOnly)
            .contentTransition(.symbolEffect(.replace))
            .buttonStyle(CrestChromeButtonStyle(controlSize: Self.playSize))
            .disabled(media.playback == nil)
        }
    }

    @ViewBuilder private var artwork: some View {
        if let image = card.flatMap(source.artwork) {
            image
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: Self.artworkSize, height: Self.artworkSize)
                .clipShape(.rect(cornerRadius: BrowserSidebarWidgetDeckStyle.artworkCornerRadius))
                .accessibilityHidden(true)
        } else {
            BrowserSidebarWidgetArtworkPlaceholder(size: Self.artworkSize)
        }
    }
}

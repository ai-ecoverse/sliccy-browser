import SwiftUI

/// Now Playing in a wide window's layout: the sidebar's own deck on a line of
/// a side, a short capsule in a bar, or its artwork where a button fits, which
/// opens the card. The editor shows its name while nothing plays.
struct MobileLayoutNowPlaying: View {
    // MARK: - Static Variables

    private static let capabilities: BrowserSidebarWidgetCapabilities = [.persistentSidebar, .mediaSessions]
    /// How wide its capsule stands in a bar.
    static let fullWidth: CGFloat = 176
    private static let artworkSize: CGFloat = 28
    private static let playSize = CGSize(width: 36, height: CrestLayout.minimumHitTarget)
    private static let cardWidth = BrowserChromeLayout.sidebarIdealWidth

    // MARK: - Variables

    let piece: LayoutPiece
    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    @Environment(\.browserSidebarWidgetRuntime) private var runtime
    @State private var showsCard = false

    private var instance: BrowserSidebarWidgetInstance? {
        Self.instance(of: runtime, isPrivateBrowsing: context.browser.isPrivateBrowsing)
    }

    private var session: BrowserMediaSessionSnapshot? {
        guard case .nowPlaying(let session) = instance?.presentation else { return nil }
        return session
    }

    var body: some View {
        switch form {
        case .line:
            if instance == nil, context.isArranging {
                MobileLayoutStandIn(piece: piece)
                    .fixedSize(horizontal: false, vertical: true)
            } else if BrowserSidebarWidgetHost.isShown(
                sidebarIsPresented: true, isPrivateBrowsing: context.browser.isPrivateBrowsing)
            {
                BrowserSidebarWidgetHost(
                    capabilities: Self.capabilities, activateMediaSession: context.showMedia,
                    ownerFaviconData: context.faviconData)
            }
        case .row, .bar:
            MobileLayoutFoldingPiece(fullWidth: Self.fullWidth) {
                capsule
            } folded: {
                button.modifier(MobileLayoutRunGlass())
            }
        case .rail:
            if instance != nil || context.isArranging { button }
        case .column, .menu:
            EmptyView()
        }
    }

    // MARK: - Actions - Finding

    /// What the window shows as playing: the first of the deck, and nothing in
    /// a private window.
    static func instance(
        of runtime: BrowserSidebarWidgetRuntime?, isPrivateBrowsing: Bool
    ) -> BrowserSidebarWidgetInstance? {
        guard BrowserSidebarWidgetHost.isShown(sidebarIsPresented: true, isPrivateBrowsing: isPrivateBrowsing)
        else { return nil }
        return runtime?.instances(capabilities: capabilities).first
    }

    // MARK: - Actions - Drawing

    /// What plays, which shows its tab, and play or pause.
    private var capsule: some View {
        HStack(spacing: 0) {
            Button {
                if let session { context.showMedia(of: session.owner) }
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
            showsCard = instance != nil
        } label: {
            artwork
        }
        .modifier(MobileLayoutButtonLook(form: .bar))
        .accessibilityLabel("Now Playing")
        .crestPopover(isPresented: $showsCard, arrowEdge: .top) {
            if let instance {
                BrowserSidebarWidgetCardContent(
                    instance: instance, perform: { action, id in runtime?.perform(action, on: id) },
                    activateMediaSession: context.showMedia, ownerFaviconData: context.faviconData
                )
                .padding(CrestSpacing.medium)
                .frame(width: Self.cardWidth)
            }
        }
        .onChange(of: instance == nil) { _, isGone in if isGone { showsCard = false } }
    }

    private var title: Text {
        session.map { Text(verbatim: $0.displayTitle) } ?? Text("Now Playing")
    }

    @ViewBuilder private var playback: some View {
        if let instance {
            let isPlaying = session?.playbackState == .playing && instance.availableActions.contains(.pause)
            Button(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill") {
                runtime?.perform(isPlaying ? .pause : .play, on: instance.id)
            }
            .labelStyle(.iconOnly)
            .contentTransition(.symbolEffect(.replace))
            .buttonStyle(CrestChromeButtonStyle(controlSize: Self.playSize))
            .disabled(!instance.availableActions.contains(isPlaying ? .pause : .play))
        }
    }

    @ViewBuilder private var artwork: some View {
        if let data = session?.artworkData, let image = BrowserSidebarWidgetArtwork.image(from: data) {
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

import SwiftUI

/// A widget's compact face: a short row of its artwork and its title, with
/// the widget's controls over the title's end and a chevron to its full card.
/// They show while the pointer is over it, or always for a finger, which gets
/// play alone; an update keeps the step it waits on in view.
struct BrowserSidebarWidgetCompactFace: View {
    // MARK: - Variables

    let instance: BrowserSidebarWidgetInstance
    let perform: (BrowserSidebarWidgetAction, BrowserSidebarWidgetID) -> Void
    let activateMediaSession: (BrowserTabRuntimeAssignment) -> Void
    /// Switches the deck to its full cards, or nil where the deck has one
    /// look.
    var showFull: (() -> Void)?
    /// Zero identifies the front face; what a face behind it holds fades with
    /// depth.
    var depth = 0
    /// Faces behind the front one use its height.
    var fixedHeight: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserApplicationIcon) private var applicationIcon
    @Environment(\.browserInteractionCapabilities) private var interaction
    @State private var isHovering = false

    private var metrics: BrowserSidebarWidgetMetrics { interaction.widgetMetrics }
    private var showsControls: Bool { metrics.showsControls(isHovering: isHovering) }

    // MARK: - Actions - Presentation

    var body: some View {
        let shape = metrics.shape
        HStack(spacing: metrics.controlSpacing) {
            identity
            controls
        }
        .padding(.trailing, metrics.trailingInset)
        .frame(
            maxWidth: .infinity, minHeight: metrics.height, maxHeight: metrics.growsWithText ? nil : metrics.height
        )
        .frame(height: fixedHeight)
        .opacity(BrowserSidebarWidgetDeckStyle.contentOpacity(forDepth: depth))
        .modifier(BrowserSidebarWidgetCardContentFade(depth: depth))
        .background { CrestSurfaceLayer(shape: shape) }
        .overlay { shape.strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline) }
        .contentShape(shape)
        .onHover { isHovering = $0 }
        .animation(CrestMotion.press.unlessReducingMotion(reduceMotion), value: isHovering)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: instance.presentation.title))
    }

    /// The artwork and the title, which show the playing tab. They take a
    /// press anywhere from the face's leading edge to its controls.
    private var identity: some View {
        Button {
            if case .nowPlaying(let session) = instance.presentation { activateMediaSession(session.owner) }
        } label: {
            HStack(spacing: metrics.artworkSpacing) {
                artwork
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title)
                        .font(metrics.titleFont)
                        .lineLimit(1)
                    if let detail {
                        Text(verbatim: detail)
                            .font(metrics.detailFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, metrics.leadingInset)
            .frame(minHeight: metrics.height)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(identityLabel)
        .accessibilityValue(Text(verbatim: detail ?? ""))
        .help(Text(verbatim: title))
    }

    /// The widget's controls: the player's, while they show, and an update's
    /// next step always; then the chevron to the card.
    @ViewBuilder private var controls: some View {
        switch instance.presentation {
        case .nowPlaying(let session):
            if showsControls {
                transport(session)
                    .transition(.opacity)
            }
        case .softwareUpdate:
            if let step = updateStep, let button = step.cardButton {
                Button {
                    perform(step, instance.id)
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
        if showsControls, let showFull {
            Button(action: showFull) {
                Image(systemName: WidgetLook.full.chevronSymbol)
                    .font(metrics.chevronFont)
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: metrics.controlSize))
            .accessibilityLabel(Text(WidgetLook.full.title))
            .help(Text(WidgetLook.full.title))
            .transition(.opacity)
        }
    }

    /// Play or pause, with back and forward either side where the face has
    /// room for them, each where the page offers it, from left to right
    /// whichever way the interface reads.
    private func transport(_ session: BrowserMediaSessionSnapshot) -> some View {
        let isPlaying = session.playbackState == .playing && instance.availableActions.contains(.pause)
        let toggle: BrowserSidebarWidgetAction = isPlaying ? .pause : .play
        return HStack(spacing: 0) {
            if metrics.offersTrackSteps { control(.previousTrack, symbol: "backward.fill", title: "Previous") }
            control(toggle, symbol: isPlaying ? "pause.fill" : "play.fill", title: isPlaying ? "Pause" : "Play")
            if metrics.offersTrackSteps { control(.nextTrack, symbol: "forward.fill", title: "Next") }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private func control(
        _ action: BrowserSidebarWidgetAction, symbol: String, title: LocalizedStringResource
    ) -> some View {
        if instance.availableActions.contains(action) {
            Button {
                perform(action, instance.id)
            } label: {
                Image(systemName: symbol)
                    .font(metrics.controlFont)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: metrics.controlSize))
            .accessibilityLabel(Text(title))
            .help(Text(title))
        }
    }

    // MARK: - Actions - Reading

    private var title: String {
        instance.faceTitle
    }

    /// The playing tab's title, or nothing for an update.
    private var detail: String? {
        guard case .nowPlaying(let session) = instance.presentation else { return nil }
        return session.ownerDisplayTitle
    }

    /// What the artwork and the title say to VoiceOver: for something
    /// playing, where a press goes. The tab's own title follows as the value.
    private var identityLabel: Text {
        guard case .nowPlaying(let session) = instance.presentation else { return Text(verbatim: title) }
        return Text("Show tab playing \(session.displayTitle)")
    }

    private var updateStep: BrowserSidebarWidgetAction? {
        instance.updateStep
    }

    /// The playing tab's artwork or the placeholder its card shows, or
    /// Crest's icon for an update.
    @ViewBuilder private var artwork: some View {
        let size = metrics.artworkSize
        switch instance.presentation {
        case .nowPlaying(let session):
            if let data = session.artworkData, let image = BrowserSidebarWidgetArtwork.image(from: data) {
                image
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(.rect(cornerRadius: BrowserSidebarWidgetDeckStyle.artworkCornerRadius))
                    .accessibilityHidden(true)
            } else {
                BrowserSidebarWidgetArtworkPlaceholder(size: size)
            }
        case .softwareUpdate:
            if let applicationIcon {
                applicationIcon
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .accessibilityHidden(true)
            } else {
                CrestIconTile(
                    systemImage: instance.presentation.symbol, color: CrestBrandTheme.accent, size: size,
                    symbolSize: size * 0.45
                )
                .accessibilityHidden(true)
            }
        }
    }
}

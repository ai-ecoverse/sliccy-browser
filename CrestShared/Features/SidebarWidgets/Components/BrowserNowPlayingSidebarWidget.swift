import SwiftUI

struct BrowserNowPlayingSidebarWidget: View {
    let card: SidebarWidgetCard
    let media: NowPlayingWidgetCard
    let source: BrowserSidebarWidgetSource

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var artworkSize =
        BrowserSidebarWidgetDeckStyle.artworkSize
    @ScaledMetric(relativeTo: .footnote) private var faviconSize =
        BrowserSidebarWidgetDeckStyle.faviconSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            mediaIdentityButton
                .padding(
                    .top,
                    BrowserSidebarWidgetDeckStyle.nowPlayingSectionSpacing
                )
            transportRow
                .padding(
                    .top,
                    BrowserSidebarWidgetDeckStyle.nowPlayingSectionSpacing
                )
        }
        .overlay(alignment: .topTrailing) {
            // Reserve the touch target without increasing the title row height.
            HStack(spacing: 0) {
                BrowserSidebarWidgetLookChevron()
                dismissButton
            }
        }
        .padding(.top, -CrestSpacing.extraSmall)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(card.kind.cardLabel))
    }

    /// Keeps tab activation and dismissal in separate hit targets.
    private var headerRow: some View {
        Button {
            showOwner()
        } label: {
            Text(verbatim: media.ownerTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(
                    minHeight: BrowserSidebarWidgetDeckStyle.quietControlDiameter,
                    alignment: .leading
                )
                .padding(
                    .trailing,
                    BrowserSidebarWidgetDeckStyle.quietControlDiameter
                        + CrestSpacing.extraSmall
                )
                .modifier(BrowserSidebarWidgetLookChevronClearance(hasHide: card.corner != nil))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: media.ownerLabel))
        .help(Text(SidebarWidgetAction.showTab.help))
    }

    private var mediaIdentityButton: some View {
        Button {
            showOwner()
        } label: {
            HStack(spacing: CrestSpacing.small) {
                artwork

                VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
                    Text(verbatim: media.title)
                        .font(CrestTypography.metadata.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let detail = media.detail {
                        Text(verbatim: detail)
                            .font(CrestTypography.compactMetadata)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .crestHoverSurface(cornerRadius: CrestRadius.compact)
        .accessibilityLabel(Text(verbatim: media.mediaLabel))
        .help(Text(SidebarWidgetAction.showTab.help))
    }

    @ViewBuilder
    private var dismissButton: some View {
        if let corner = card.corner {
            Button {
                source.perform(corner, on: card)
            } label: {
                Image(systemName: corner.symbol)
            }
            .buttonStyle(
                BrowserSidebarWidgetQuietControlStyle(alignment: .topTrailing)
            )
            .accessibilityLabel(Text(corner.accessibilityLabel))
            .help(Text(corner.help))
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if let image = source.artwork(of: card) {
            image
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .compositingGroup()
                .clipShape(artworkShape)
                .frame(width: artworkSize, height: artworkSize)
                .accessibilityHidden(true)
        } else {
            BrowserSidebarWidgetArtworkPlaceholder(size: artworkSize)
        }
    }

    private var artworkShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: BrowserSidebarWidgetDeckStyle.artworkCornerRadius,
            style: .continuous
        )
    }

    /// Centers transport controls between the tab and volume actions. They run
    /// from left to right whichever way the interface reads, as time does on
    /// any player.
    private var transportRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                cornerSlot { ownerFaviconButton }
                Spacer(minLength: 0)
                HStack(spacing: CrestSpacing.small) {
                    ForEach(media.transport, id: \.transportPlace) { action in
                        if action.isProminent {
                            playbackButton
                        } else {
                            transportButton(action)
                        }
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                Spacer(minLength: 0)
                cornerSlot { volumeButton }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 0) {
                cornerSlot { ownerFaviconButton }
                Spacer(minLength: 0)
                playbackButton
                Spacer(minLength: 0)
                cornerSlot { volumeButton }
            }
            .frame(maxWidth: .infinity)

            playbackButton
                .frame(maxWidth: .infinity)
        }
    }

    private func cornerSlot(
        @ViewBuilder content: () -> some View
    ) -> some View {
        content()
            .frame(
                width: BrowserSidebarWidgetDeckStyle.quietControlHitTarget,
                height: BrowserSidebarWidgetDeckStyle.quietControlHitTarget
            )
    }

    private var ownerFaviconButton: some View {
        Button {
            showOwner()
        } label: {
            faviconContent
                .frame(width: faviconSize, height: faviconSize)
        }
        .buttonStyle(BrowserSidebarWidgetQuietControlStyle())
        .accessibilityLabel(Text(verbatim: media.mediaLabel))
        .help(Text(SidebarWidgetAction.showTab.help))
    }

    private func showOwner() {
        source.perform(.showTab, on: card)
    }

    @ViewBuilder
    private var faviconContent: some View {
        if let image = source.favicon(of: card) {
            image
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            Image(systemName: SidebarWidgetAction.showTab.symbol)
                .font(CrestTypography.metadata)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var volumeButton: some View {
        if let mute = media.mute {
            Button {
                source.perform(mute, on: card)
            } label: {
                Image(systemName: mute.symbol)
                    .contentTransition(.symbolEffect(.replace))
                    .animation(pressAnimation, value: mute)
            }
            .buttonStyle(BrowserSidebarWidgetQuietControlStyle())
            .accessibilityLabel(Text(mute.accessibilityLabel))
            .accessibilityValue(mute == .unmute ? Text("Muted") : Text("Unmuted"))
            .help(Text(mute.help))
        }
    }

    @ViewBuilder
    private var playbackButton: some View {
        if let action = media.playback {
            Button {
                source.perform(action, on: card)
            } label: {
                Image(systemName: action.symbol)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(
                        width: BrowserSidebarWidgetDeckStyle.focalControlDiameter,
                        height: BrowserSidebarWidgetDeckStyle.focalControlDiameter
                    )
                    .contentShape(.circle)
                    .animation(pressAnimation, value: action)
            }
            // A fill rather than material, which disappears on the card's
            // own material.
            .buttonStyle(
                CrestChromeButtonStyle(
                    controlSize: nil, cornerRadius: BrowserSidebarWidgetDeckStyle.focalControlDiameter / 2,
                    showsRestingFill: true)
            )
            .frame(
                width: BrowserSidebarWidgetDeckStyle.quietControlHitTarget,
                height: BrowserSidebarWidgetDeckStyle.quietControlHitTarget
            )
            .contentShape(.circle)
            .accessibilityLabel(Text(action.accessibilityLabel))
            .help(Text(action.help))
        }
    }

    private func transportButton(_ action: SidebarWidgetAction) -> some View {
        Button {
            source.perform(action, on: card)
        } label: {
            Image(systemName: action.symbol)
        }
        .buttonStyle(BrowserSidebarWidgetQuietControlStyle())
        .accessibilityLabel(Text(action.accessibilityLabel))
        .help(Text(action.help))
    }

    private var pressAnimation: Animation? {
        CrestMotion.press.unlessReducingMotion(reduceMotion)
    }
}

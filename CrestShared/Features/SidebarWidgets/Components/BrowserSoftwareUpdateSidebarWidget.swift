import SwiftUI

struct BrowserSoftwareUpdateSidebarWidget: View {
    // MARK: - Variables

    let card: SidebarWidgetCard
    let update: SoftwareUpdateWidgetCard
    let source: BrowserSidebarWidgetSource

    @Environment(\.browserSoftwareUpdateReleasePage) private var openReleasePage

    var body: some View {
        VStack(alignment: .leading, spacing: BrowserSidebarWidgetDeckStyle.contentSpacing) {
            headerRow
            progressZone
            actions
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 0) {
                BrowserSidebarWidgetLookChevron()
                hideButton
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(card.kind.cardLabel))
    }

    // MARK: - Actions - Layout

    private var headerRow: some View {
        HStack(alignment: .top, spacing: CrestSpacing.small) {
            BrowserSoftwareUpdateApplicationIcon()
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
                titleLines
                if let notes = update.releaseNotes, let version = update.version, let openReleasePage {
                    Button {
                        openReleasePage(version: version)
                    } label: {
                        Text(notes.title)
                    }
                    .buttonStyle(.plain)
                    .font(CrestTypography.metadata.weight(.medium))
                    .foregroundStyle(CrestBrandTheme.accent)
                    .accessibilityLabel(Text(notes.accessibilityLabel))
                    .help(Text(notes.help))
                }
            }
            .layoutPriority(1)
        }
    }

    /// The title and the version, which stand beside the corner controls and
    /// fade under the chevron while it shows. The link below them stays clear
    /// of both.
    private var titleLines: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
            HStack(spacing: CrestSpacing.extraSmall) {
                Text(verbatim: update.title)
                    .font(.subheadline.weight(.semibold))
                if update.isTest {
                    Text("TEST")
                        .font(CrestTypography.badge)
                        .padding(.horizontal, CrestSpacing.extraSmall)
                        .padding(
                            .vertical,
                            BrowserSidebarWidgetDeckStyle.badgeVerticalPadding
                        )
                        .background(
                            CrestColor.warningFill,
                            in: .capsule
                        )
                        .accessibilityLabel("Test fixture")
                }
            }
            .lineLimit(1)

            if let versionLine = update.versionLine {
                Text(verbatim: versionLine)
                    .font(CrestTypography.metadata)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(
            .trailing,
            card.corner != nil ? BrowserSidebarWidgetDeckStyle.quietControlDiameter + CrestSpacing.extraSmall : 0
        )
        .modifier(BrowserSidebarWidgetLookChevronClearance(hasHide: card.corner != nil))
    }

    @ViewBuilder
    private var hideButton: some View {
        if let corner = card.corner {
            Button {
                source.perform(corner, on: card)
            } label: {
                Image(systemName: corner.symbol)
            }
            .buttonStyle(BrowserSidebarWidgetQuietControlStyle(alignment: .topTrailing))
            .accessibilityLabel(Text(corner.accessibilityLabel))
            .help(Text(corner.help))
        }
    }

    @ViewBuilder
    private var progressZone: some View {
        if let progress = update.progress {
            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .tint(CrestBrandTheme.accent)
                .accessibilityLabel(Text(verbatim: update.status))
        } else if update.isWorking {
            HStack(spacing: CrestSpacing.small) {
                ProgressView()
                    .controlSize(.small)
                Text(verbatim: update.status)
                    .font(CrestTypography.metadata)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(verbatim: update.status))
        }

        if let message = update.message {
            Text(verbatim: message)
                .font(CrestTypography.metadata)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    /// The card's buttons side by side, as wide as one another, where each
    /// has room for the longest of their names, and one above the other
    /// where a name would break.
    @ViewBuilder
    private var actions: some View {
        if !update.actions.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: CrestSpacing.small) {
                    actionButtons(alike: true)
                }
                VStack(spacing: CrestSpacing.small) {
                    actionButtons(alike: false)
                }
            }
        }
    }

    /// Each button the card offers, in order, the first prominent one as the
    /// card's primary button, each asking for the room of the longest name
    /// where they stand `alike`.
    @ViewBuilder
    private func actionButtons(alike: Bool) -> some View {
        let primary = update.actions.first(where: \.isProminent)
        ForEach(update.actions, id: \.self) { action in
            actionButton(action, alike: alike, style: action == primary ? .crestPrimary : .crestSecondary)
        }
        // The design system's buttons at the card's compact size.
        .controlSize(.small)
    }

    /// The card's button for `action`: a link to the update's release page, or
    /// a button that performs it.
    @ViewBuilder
    private func actionButton(
        _ action: SidebarWidgetAction,
        alike: Bool,
        style: CrestButtonStyle
    ) -> some View {
        let label = ZStack {
            if alike {
                ForEach(update.actions, id: \.self) { buttonLabel($0).hidden() }
            }
            buttonLabel(action)
        }
        .frame(maxWidth: .infinity)
        if action == .viewRelease, let page = update.informationURL.flatMap(URL.init(string:)) {
            Link(destination: page) { label }
                .buttonStyle(style)
        } else {
            Button {
                source.perform(action, on: card)
            } label: {
                label
            }
            .buttonStyle(style)
            .accessibilityLabel(Text(action.accessibilityLabel))
            .help(Text(action.help))
        }
    }

    private func buttonLabel(_ action: SidebarWidgetAction) -> some View {
        Label {
            Text(action.title)
        } icon: {
            Image(systemName: action.symbol)
        }
        .labelStyle(.titleAndIcon)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct BrowserSoftwareUpdateApplicationIcon: View {
    @Environment(\.browserApplicationIcon) private var applicationIcon

    var body: some View {
        (applicationIcon ?? Image(systemName: "app.fill"))
            .resizable()
            .scaledToFit()
            .frame(
                width: BrowserSidebarWidgetDeckStyle.headerTileSize,
                height: BrowserSidebarWidgetDeckStyle.headerTileSize
            )
    }
}

extension EnvironmentValues {
    /// Opens the release page of the update a card presents. Nil where the
    /// shell has no window to open it in, which leaves out What's New.
    @Entry var browserSoftwareUpdateReleasePage: BrowserSoftwareUpdateReleasePageAction? = nil
}

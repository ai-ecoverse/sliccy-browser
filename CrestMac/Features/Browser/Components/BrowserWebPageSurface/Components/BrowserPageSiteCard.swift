import SwiftUI

/// What waits on the person for a page's site, over the page itself: the
/// words and choices Site Controls show it with, on the panel the page's
/// other prompts use.
struct BrowserPageSiteCard: View {
    // MARK: - Variables

    let content: SiteControlsWaitingItem.Content
    /// Whether the answer is kept, for a card that asks whether to.
    var remembers: Binding<Bool>?
    /// Puts the card away unanswered, for one that holds nothing up.
    var close: (() -> Void)?

    @State private var appearance = ContinuousClock.now

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserCredentialPromptSurface(
            accessibilityLabel: content.title,
            accessibilityIdentifier: content.identifier,
            width: .bounded(BrowserWebPageSurfaceMetrics.siteCardWidth),
            metrics: .pointer
        ) {
            VStack(alignment: .leading, spacing: BrowserWebPageSurfaceMetrics.siteCardSpacing) {
                HStack(alignment: .top, spacing: BrowserWebPageSurfaceMetrics.siteCardSpacing) {
                    CrestIconTile(
                        systemImage: content.symbol, color: CrestBrandTheme.accent,
                        size: BrowserWebPageSurfaceMetrics.siteCardIconSize,
                        symbolSize: BrowserWebPageSurfaceMetrics.siteCardSymbolSize)
                    VStack(alignment: .leading, spacing: 1) {
                        content.title
                            .font(CrestTypography.display(15, relativeTo: .headline))
                            .fixedSize(horizontal: false, vertical: true)
                        content.detail
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let close { closeButton(close) }
                }
                HStack(spacing: CrestSpacing.small) {
                    if let label = content.rememberLabel, let remembers {
                        Toggle(isOn: remembers) { Text(verbatim: label) }
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("site-permission-remember")
                    }
                    Spacer(minLength: 0)
                    if let deny = content.deny { SiteControlsWaitingButton(button: settled(deny)) }
                    if let allow = content.primary { SiteControlsWaitingButton(button: settled(allow)) }
                }
                .controlSize(.small)
            }
        }
        .onAppear { AccessibilityNotification.Announcement(content.announcement).post() }
    }

    private func closeButton(_ close: @escaping () -> Void) -> some View {
        Button("Close", systemImage: "xmark", action: close)
            .labelStyle(.iconOnly)
            .font(.caption.weight(.semibold))
            .buttonStyle(
                CrestChromeButtonStyle(
                    controlSize: CGSize(width: CrestLayout.pointerHitTarget, height: CrestLayout.pointerHitTarget),
                    tint: .secondary)
            )
            .help("Close")
    }

    // MARK: - Actions - Answering

    /// `button`, once the card has shown long enough to be answered. A click
    /// already on its way to the page, or to the card this one follows, was
    /// never meant for it.
    private func settled(_ button: SiteControlsWaitingItem.Content.Button) -> SiteControlsWaitingItem.Content.Button {
        var settled = button
        settled.action = {
            guard appearance.duration(to: .now) >= BrowserWebPageSurfaceMetrics.siteCardAnswerDelay else { return }
            button.action()
        }
        return settled
    }
}

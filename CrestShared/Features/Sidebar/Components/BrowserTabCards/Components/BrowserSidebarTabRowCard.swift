import SwiftUI

/// Draws a tab's row as a card: the row's own content is the head, with the
/// tab's page under it. What the row answers stays on the row, so its rename,
/// icon, close button, menu, drag and zoom are those of any other.
struct BrowserSidebarTabRowCard: ViewModifier {
    // MARK: - Variables

    let configuration: BrowserSidebarTabRowConfiguration
    let card: BrowserTabCard
    var isHovering = false
    var statusMarks: [BrowserTabStatusMark]?
    /// Shows the tab, or nil for a picture of the card, which answers nothing.
    var activate: (() -> Void)?

    @Environment(\.browserTabPictures) private var pictures
    @State private var pageTopIsDark: Bool?

    /// Light or dark as the top of the page is, read at once where its picture
    /// is ready, so a card that scrolls back never changes in view.
    private var headScheme: ColorScheme? {
        let ready = pictures?.readyPicture(for: configuration.tab.id, width: card.width)
        return (ready?.topIsDark ?? pageTopIsDark).map { $0 ? .dark : .light }
    }

    private var isHighlighted: Bool {
        isHovering
            || (!configuration.context.isPicking
                && BrowserSidebarSelection.showsSelected(.tab(configuration.tab.id), in: configuration.context))
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let accent = BrowserTabCard.accent(
            of: configuration.context.space, shownAs: configuration.spacePresentation)
        BrowserTabCardFace(
            card: card, accent: accent, isShown: configuration.isSelected, isHighlighted: isHighlighted,
            isPicked: configuration.context.picks(.tab(configuration.tab.id)), headScheme: headScheme, open: activate
        ) {
            content
                .frame(maxWidth: .infinity, minHeight: card.headHeight)
                .background { status(accent: accent) }
        } picture: {
            BrowserTabCardPicture(
                tab: configuration.tab, context: configuration.context, size: card.pictureSize,
                headHeight: card.headHeight, topIsDark: $pageTopIsDark)
        }
    }

    /// The tab's loading and media marks, behind the head alone.
    @ViewBuilder
    private func status(accent: Color) -> some View {
        if statusMarks?.isEmpty != true {
            BrowserTabStatusSurfaces(
                tab: BrowserTabStatusSource(
                    tabID: configuration.tab.id, context: configuration.context,
                    canAct: { configuration.isCurrentAndUnlocked }),
                style: BrowserTabStatusSurfaceStyle(
                    accent: accent, cornerRadius: card.cornerRadius, barOpacity: CrestOpacity.statusSurface),
                precomputedMarks: statusMarks)
        }
    }
}

import SwiftUI

/// A Split View as one card, the size of any other: its tabs' stacked icons
/// and its name in the head, and their pages side by side under it. A tap
/// opens the split, or picks it while the sidebar picks, a drag carries it
/// whole, and its menu is the split's.
struct BrowserSplitTabCard: View {
    // MARK: - Static Variables

    /// The room between two pages, which shows the card's ground.
    private static let pageGap: CGFloat = 2

    // MARK: - Variables

    let configuration: BrowserSidebarSplitGroupRowConfiguration
    let interaction: BrowserSidebarSplitGroupRowInteractionContext
    let card: BrowserTabCard

    @Environment(\.browserTabPictures) private var pictures
    /// Whether the top of the first page is dark, which the name lies on.
    @State private var pageTopIsDark: Bool?

    private var context: BrowserSidebarListContext { configuration.context }
    private var state: BrowserSidebarReorderState { configuration.sidebarInteraction.sidebarReorderState }

    /// The tab in front of the split while the window shows it.
    private var shownTab: TabStateModel? {
        configuration.members.first { $0.id == configuration.focusedMemberID }
    }

    /// The name the person gave the split, or the shown tab's.
    private var title: String {
        configuration.choices.customTitle ?? (shownTab ?? configuration.members.first)?.shownTitle
            ?? configuration.shownTitle
    }

    private var isSelected: Bool {
        !context.isPicking
            && configuration.members.contains { BrowserSidebarSelection.showsSelected(.tab($0.id), in: context) }
    }

    private var isPicked: Bool {
        configuration.members.first.map { context.picks(.tab($0.id)) } ?? false
    }

    // MARK: - Actions - Presentation

    var body: some View {
        face(card, open: open)
            .modifier(
                BrowserSidebarSelectionAccessibilityActions(
                    item: configuration.members.first.map { .tab($0.id) }, browser: configuration.browser)
            )
            .modifier(BrowserTabCardPromotion(shownTab: shownTab, context: context))
            .overlay { BrowserSidebarTabDropZones(state: state, rowID: configuration.dragItem.rowID) }
            .modifier(
                BrowserTabSelectionTarget(
                    tabID: configuration.members.first?.id, browser: configuration.browser,
                    assignment: configuration.assignment,
                    isEnabled: configuration.isAvailableForDisplay && !interaction.isRenaming)
            )
            .browserSplitGroupDraggable(
                item: configuration.dragItem,
                members: configuration.members,
                favicons: context.favicons,
                placement: configuration.placement,
                folderID: configuration.folderID,
                reorder: configuration.reorderContext,
                showsOneRow: true,
                isEnabled: configuration.isAvailableForDisplay && configuration.capabilities.supportsOrganization
                    && !interaction.isRenaming,
                requiresSelectedSpace: true
            )
            .browserDragPicture { face(card.whole, open: nil).frame(width: card.width) }
            .browserSidebarReorderContainer(
                item: .splitGroup(configuration.dragItem),
                section: .tabs(placement: configuration.placement, folderID: configuration.folderID),
                reorder: configuration.reorderContext,
                isEnabled: configuration.isAvailableForDisplay && configuration.capabilities.supportsOrganization
            )
            .crestCollectionItemTransition()
            .accessibilityElement(children: .contain)
            .modifier(
                BrowserTabCardMenu(card: card, context: context) {
                    BrowserSidebarMenu(splitOf: configuration, interaction: interaction)
                        .onAppear { state.yieldToCompetingInteraction() }
                } preview: { whole in
                    face(whole, open: nil)
                })
    }

    private func face(_ card: BrowserTabCard, open: (() -> Void)?) -> some View {
        BrowserTabCardFace(
            card: card, accent: BrowserTabCard.accent(of: context.space, shownAs: configuration.spacePresentation),
            isShown: open != nil && configuration.isPresented, isHighlighted: open != nil && isSelected,
            isPicked: open != nil && isPicked, headScheme: headScheme(in: card), open: open
        ) {
            BrowserTabCardHead(
                title: title, titleSizeStep: card.titleSizeStep,
                spokenValue: Text("Split View with \(configuration.members.count) tabs"),
                isShown: context.isPicking ? isPicked : configuration.isPresented,
                isRenaming: open != nil && interaction.isRenaming, open: open,
                pickButton: open == nil ? nil : pickButton
            ) {
                icon(answers: open != nil)
            } field: {
                nameField
            }
        } picture: {
            pages(in: card)
        }
    }

    private var pickButton: BrowserTabPickButton? {
        guard context.isPicking, let first = configuration.members.first else { return nil }
        return BrowserTabPickButton(item: .tab(first.id), context: context)
    }

    /// Light or dark as the top of the first page is.
    private func headScheme(in card: BrowserTabCard) -> ColorScheme? {
        let ready = configuration.members.first.flatMap {
            pictures?.readyPicture(for: $0.id, width: pageWidth(in: card))
        }
        return (ready?.topIsDark ?? pageTopIsDark).map { $0 ? .dark : .light }
    }

    /// How wide each page draws.
    private func pageWidth(in card: BrowserTabCard) -> CGFloat {
        let count = CGFloat(max(configuration.members.count, 1))
        return max((card.width - (count - 1) * Self.pageGap) / count, 0)
    }

    private func pages(in card: BrowserTabCard) -> some View {
        let width = pageWidth(in: card)
        let first = configuration.members.first?.id
        return HStack(spacing: Self.pageGap) {
            ForEach(configuration.members, id: \.id) { member in
                BrowserTabCardPicture(
                    tab: member, context: context, size: CGSize(width: width, height: card.pictureSize.height),
                    iconSize: min(BrowserTabCard.blankIconSize, width / 2), headHeight: card.headHeight,
                    followsPage: member.id != first, topIsDark: member.id == first ? $pageTopIsDark : .constant(nil))
            }
        }
    }

    @ViewBuilder
    private func icon(answers: Bool) -> some View {
        // The stacked icons lean out past their own frame, toward the name.
        let icon = BrowserSidebarSplitGroupIcon(configuration: configuration)
            .padding(.trailing, configuration.emojiIcon == nil ? CrestSpacing.small : 0)
        if answers {
            icon.browserIconCustomizationPopover(
                BrowserIconCustomizationPresentation(
                    isPresented: interaction.isChoosingIcon,
                    title: "Split View Icon",
                    currentEmoji: configuration.emojiIcon,
                    showsReset: configuration.emojiIcon != nil,
                    resetTitle: "Use Stacked Icons",
                    setEmoji: interaction.setEmojiIcon,
                    reset: interaction.resetIcon))
        } else {
            icon
        }
    }

    private var nameField: some View {
        BrowserSidebarNameField(
            prompt: "Split View Name", draft: interaction.draftTitle, commit: interaction.commitTitle,
            cancel: interaction.cancelTitleEditing
        )
        .accessibilityIdentifier("split-group-rename-field")
    }

    // MARK: - Actions - Opening

    /// Shows the split, on the tab it already shows or its first one, or picks
    /// it while the sidebar picks, unless the press ended a drag.
    private func open() {
        guard configuration.isCurrentAndUnlocked, !state.suppressesActivation,
            let tab = shownTab ?? configuration.members.first
        else { return }
        context.press(tab.id)
    }
}

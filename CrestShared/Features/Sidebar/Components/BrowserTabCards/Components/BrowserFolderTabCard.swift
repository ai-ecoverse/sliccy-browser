import SwiftUI

/// A tab group as one card, the size of any other, as a folder is on a Home
/// Screen: its icon and name in the head, and under it a plate in the group's
/// color with the first cards it opens to, small, and how many tabs it holds. The
/// ring stands around it while the shown tab is inside. While the sidebar
/// picks, a tap picks the group, and its icon opens it.
///
/// What the card answers beyond the tap, its drag, its menu and what that
/// raises, belongs to the group, as it does for a group's header. While the
/// group stands open the card is out of sight, and what only one of the two
/// can have is the open group's.
struct BrowserFolderTabCard: View {
    // MARK: - Static Variables

    /// How far the group has opened as its card is gone.
    private static let goneAt: CGFloat = 0.25

    // MARK: - Variables

    let configuration: BrowserFolderGroupConfiguration
    let interaction: BrowserFolderGroupInteractionContext
    let card: BrowserTabCard
    /// Whether this is only a picture of the card, as above its menu, which
    /// answers nothing.
    var isPicture = false

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    @Environment(\.openFolder) private var openFolder
    @Environment(\.openGroup) private var openGroup
    @State private var place = BrowserFolderCardPlace()
    @AccessibilityFocusState private var hasSpokenFocus: Bool

    private var folder: FolderStateModel { configuration.folder }
    private var context: BrowserSidebarListContext { configuration.context }

    /// The group while it stands open over the card, or nil.
    private var ownOpenGroup: BrowserOpenGroup? {
        guard !isPicture, let openGroup, openGroup.groupID == folder.id else { return nil }
        return openGroup
    }

    private var isRenaming: Bool {
        !isPicture && ownOpenGroup == nil
            && interaction.editingFolderRequest.wrappedValue == configuration.folderRuntimeAssignment
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let shownTab = configuration.shownFolderTabID.flatMap { context.space.tabs.model($0) }
        let isPicking = !isPicture && context.isPicking
        let open: (() -> Void)? = isPicture ? nil : isPicking ? { pickGroup() } : { openCard() }
        let ownOpenGroup = ownOpenGroup
        BrowserTabCardFace(
            card: card, accent: BrowserTabCard.accent(of: context.space, shownAs: configuration.spacePresentation),
            isShown: !isPicture && shownTab != nil,
            isHighlighted: !isPicture && !isPicking
                && BrowserSidebarSelection.showsSelected(.folder(folder.id), in: context),
            isPicked: !isPicture && context.picks(.folder(folder.id)), open: open
        ) {
            BrowserTabCardHead(
                title: folder.shownTitle, titleSizeStep: card.titleSizeStep,
                spokenValue: Text("\(configuration.folderTabIDs.count) tabs"),
                isShown: isPicking ? context.picks(.folder(folder.id)) : shownTab != nil, isRenaming: isRenaming,
                open: open,
                openIcon: isPicking ? { openCard() } : nil,
                pickButton: isPicking ? BrowserTabPickButton(item: .folder(folder.id), context: context) : nil
            ) {
                BrowserFolderIcon(folder: folder, isExpanded: false, metrics: configuration.headerMetrics)
            } field: {
                nameField
            }
        } picture: {
            BrowserFolderCardPlate(folder: folder, context: context, card: card)
        }
        .modifier(BrowserTabCardPromotion(shownTab: zoomSource(for: shownTab), context: context))
        .overlay {
            if !isPicture, let state = sidebarInteraction?.sidebarReorderState {
                BrowserFolderCardDropHighlight(
                    state: state, folderID: folder.id, cornerRadius: card.cornerRadius)
            }
        }
        .modifier(BrowserOpenGroupFade(progress: ownOpenGroup?.isOpen == true ? 1 : 0, hidden: Self.goneAt, shown: 0))
        .accessibilityFocused($hasSpokenFocus)
        .onChange(of: ownOpenGroup) { previous, current in
            if current == nil, previous?.returnsToCard == true { hasSpokenFocus = true }
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { [place] frame in
            place.measuredFrame = frame
        }
        .onAppear { place.isDrawn = true }
        .onDisappear { place.isDrawn = false }
    }

    /// The tab whose page zooms from the card: the shown one, unless a group
    /// that stands open has a card of its own for it.
    private func zoomSource(for shownTab: TabStateModel?) -> TabStateModel? {
        guard !isPicture, let shownTab else { return nil }
        guard let openGroup else { return shownTab }
        return context.space.tabIDs(inFolder: openGroup.groupID).contains(shownTab.id) ? nil : shownTab
    }

    private var nameField: some View {
        BrowserSidebarNameField(
            prompt: folder.kind.namePrompt, draft: interaction.draftTitle, commit: interaction.commitTitle,
            cancel: interaction.cancelTitleEditing)
    }

    // MARK: - Actions - Opening

    /// Opens the group over the list, out of its card, unless the press ended
    /// a drag.
    private func openCard() {
        guard configuration.isCurrentAndUnlocked,
            sidebarInteraction?.sidebarReorderState.suppressesActivation != true
        else { return }
        openFolder?(BrowserFolderCardOrigin(folder: folder, context: context, card: card, place: place))
    }

    /// Picks the group with all it holds, or lets go of it, unless the press
    /// ended a drag.
    private func pickGroup() {
        guard sidebarInteraction?.sidebarReorderState.suppressesActivation != true else { return }
        BrowserSidebarPicks.press(.folder(folder.id), in: context)
    }
}

/// The plate under a group's head, in the group's color: up to four of the
/// cards it opens to, two by two, and how many tabs it holds. A Split View is
/// one of them, as it is in the open group. The plate's color reaches
/// up behind the head, so the card is one surface. Where only a strip of the
/// card shows, the pictures stand in one line that fits it.
private struct BrowserFolderCardPlate: View {
    // MARK: - Static Variables

    // MARK: - Variables

    let folder: FolderStateModel
    let context: BrowserSidebarListContext
    let card: BrowserTabCard

    private var layout: BrowserFolderCardPlateLayout { BrowserFolderCardPlateLayout(card: card) }
    private var items: [BrowserSidebarListItem] {
        guard context.space.folders.contains(folder.id) else { return [] }
        return BrowserSidebarListItem.items(of: context.space.sidebar.inside(folder.id), in: context.space)
    }
    private var tabCount: Int { context.space.tabIDs(inFolder: folder.id).count }

    // MARK: - Actions - Presentation

    var body: some View {
        let layout = layout
        folder.displayColor.color
            .opacity(CrestOpacity.statusSurface)
            .padding(.top, -card.headHeight)
            .overlay(alignment: .topLeading) {
                pictures(layout)
                    .padding(BrowserFolderCardPlateLayout.inset)
                    .frame(width: layout.shownSize.width, height: layout.shownSize.height, alignment: .topLeading)
                    .overlay(alignment: card.isCovered ? .trailing : .bottomTrailing) { count }
            }
    }

    private func pictures(_ layout: BrowserFolderCardPlateLayout) -> some View {
        let size = layout.pictureSize
        let inset = BrowserFolderCardPlateLayout.inset
        return LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(size.width), spacing: inset), count: layout.columnCount),
            alignment: .leading, spacing: inset
        ) {
            ForEach(items.prefix(layout.pictureCount)) { item in
                BrowserFolderCardMiniature(item: item, context: context, size: size)
                    .clipShape(.rect(cornerRadius: BrowserFolderCardPlateLayout.cornerRadius, style: .continuous))
            }
        }
        .fixedSize()
    }

    private var count: some View {
        Text(tabCount, format: .number)
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.primary)
            .padding(.horizontal, CrestSpacing.small)
            .padding(.vertical, CrestSpacing.extraExtraSmall)
            .background(BrowserCardGround(shape: Capsule()))
            .padding(BrowserFolderCardPlateLayout.inset + CrestSpacing.extraSmall)
    }
}

/// One card of a group, small and without its head: a tab's page, a Split
/// View's pages side by side, or the color of a group inside this one over the
/// first pages in it.
private struct BrowserFolderCardMiniature: View {
    // MARK: - Static Variables

    private static let iconSize: CGFloat = 18
    /// The room between a Split View's two pages.
    private static let pageGap: CGFloat = 1
    /// How many pages of a group inside this one show.
    private static let nestedLimit = 4

    // MARK: - Variables

    let item: BrowserSidebarListItem
    let context: BrowserSidebarListContext
    let size: CGSize

    @Environment(\.colorScheme) private var colorScheme

    // MARK: - Actions - Presentation

    var body: some View {
        switch item.content {
        case .tab(let tab):
            page(tab, size: size)
        case .split(_, let members):
            let count = CGFloat(max(members.count, 1))
            let width = max((size.width - (count - 1) * Self.pageGap) / count, 0)
            HStack(spacing: Self.pageGap) {
                ForEach(members, id: \.id) { page($0, size: CGSize(width: width, height: size.height)) }
            }
            .background(BrowserTabCard.ground(in: colorScheme))
        case .folder(let folder):
            nested(folder)
        }
    }

    private func nested(_ folder: FolderStateModel) -> some View {
        let gap = CrestSpacing.extraSmall
        let small = CGSize(width: max((size.width - 3 * gap) / 2, 0), height: max((size.height - 3 * gap) / 2, 0))
        let tabs = context.space.tabIDs(inFolder: folder.id).prefix(Self.nestedLimit)
            .compactMap { context.space.tabs.model($0) }
        return ZStack(alignment: .topLeading) {
            BrowserTabCard.ground(in: colorScheme)
            folder.displayColor.color.opacity(CrestOpacity.statusSurface)
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(small.width), spacing: gap), count: 2), alignment: .leading,
                spacing: gap
            ) {
                ForEach(tabs, id: \.id) { tab in
                    page(tab, size: small).clipShape(.rect(cornerRadius: gap, style: .continuous))
                }
            }
            .fixedSize()
            .padding(gap)
        }
        .frame(width: size.width, height: size.height)
    }

    private func page(_ tab: TabStateModel, size: CGSize) -> some View {
        BrowserTabCardPicture(
            tab: tab, context: context, size: size, iconSize: min(Self.iconSize, size.width / 2))
    }
}

/// A shape in the color cards stand on.
private struct BrowserCardGround<GroundShape: Shape>: View {
    let shape: GroundShape

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        shape.fill(BrowserTabCard.ground(in: colorScheme))
    }
}

/// Lights a group's card while letting go would put the lifted tabs in it. It
/// reads the drag itself, so only it redraws as the drag moves.
private struct BrowserFolderCardDropHighlight: View {
    let state: BrowserSidebarReorderState
    let folderID: UUID
    let cornerRadius: CGFloat

    var body: some View {
        if state.picture.isTargetedFolder(folderID), state.lift != nil {
            BrowserFolderNestDropHighlight.Outline(cornerRadius: cornerRadius)
                .transition(.opacity)
        }
    }
}

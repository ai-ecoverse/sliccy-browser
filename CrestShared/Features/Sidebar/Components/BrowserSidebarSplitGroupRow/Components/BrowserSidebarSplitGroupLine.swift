import SwiftUI

/// A split as one row, as a tab holding tabs: each of its tabs side by side,
/// each the same tab row the rest of the list draws, so a tab is focused,
/// closed or dragged out of the split as anywhere else. A small chevron stands
/// at the row's leading end: a press opens the split out into a list, a drag
/// carries it whole, and its menu holds the split's actions. In a pointer
/// sidebar it shows while the pointer is over that end, in the first tab's
/// inset and clear of its favicon and title. In a touch one it always shows,
/// in a lane of its own before the first tab, but while the sidebar picks.
struct BrowserSidebarSplitGroupLine: View {
    // MARK: - Variables

    let configuration: BrowserSidebarSplitGroupRowConfiguration
    let interaction: BrowserSidebarSplitGroupRowInteractionContext

    @Environment(\.sidebarRowContentIndent) private var folderIndent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPointerOverChevron = false
    /// Whether each part is wide enough for a close button.
    @State private var partsFitControl = false
    private var tabScale: Double { BrowserDeviceAppearanceStore.shared.tabSize }
    private var metrics: BrowserSidebarSplitGroupRowMetrics { configuration.metrics }

    var body: some View {
        let count = configuration.members.count
        let controlPartWidth = metrics.controlPartWidth
        BrowserSidebarSplitGroupSections(leadingIndent: firstTabIndent) {
            // Each member keeps its own identity, as an opened split's do.
            ForEach(configuration.members, id: \.id) { member in
                BrowserSidebarTabRow(
                    tab: member, context: configuration.context, isSplitGroupMember: true, splitShare: share
                )
                .equatable()
                .id(member.id)
                // The first tab moves its favicon in past the folders around
                // the split, as a tab of its own does; the others start
                // theirs at their own leading edge.
                .environment(
                    \.sidebarRowContentIndent, member.id == configuration.members.first?.id ? firstTabIndent : 0
                )
                .overlay(alignment: .leading) { divider(before: member) }
            }
        }
        .onGeometryChange(for: Bool.self) { proxy in
            guard let controlPartWidth else { return false }
            return proxy.size.width >= controlPartWidth * CGFloat(count)
        } action: { fits in
            partsFitControl = fits
        }
        .padding(.leading, lane)
        .overlay(alignment: .leading) {
            if metrics.alwaysShowsChevron {
                if !configuration.context.isPicking { disclosure.padding(.leading, chevronOffset) }
            } else {
                // The row's leading end, through the first tab's favicon,
                // shows the chevron while the pointer is over it.
                disclosure
                    .frame(width: chevronReach, alignment: .leading)
                    .frame(maxHeight: .infinity)
                    .modifier(BrowserPlatformRowHoverModifier(isHovering: $isPointerOverChevron))
            }
        }
    }

    /// The line before a tab, gone on both sides of the shown tab, whose plate
    /// has edges of its own.
    @ViewBuilder
    private func divider(before member: TabStateModel) -> some View {
        if metrics.partDividerHeight > 0, let index = configuration.members.firstIndex(where: { $0 === member }),
            index > 0
        {
            let isBesideShownTab = configuration.members[(index - 1)...index]
                .contains { $0.id == configuration.focusedMemberID }
            Rectangle()
                .fill(.primary.opacity(CrestOpacity.splitDivider))
                .frame(width: 1, height: metrics.partDividerHeight)
                .padding(.leading, -0.5)
                .opacity(isBesideShownTab ? 0 : 1)
                .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: isBesideShownTab)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The chevron, at the row's edge: in the first tab's inset, in that tab's
    /// ink, or in its own lane. It takes clicks only while it shows, so the
    /// rest of the time the inset is the tab's as any row's is.
    private var disclosure: some View {
        Button(action: open) {
            BrowserSidebarSplitGroupChevron(isListed: false, glyphSize: configuration.chevronSize)
                .modifier(BrowserSelectedTabRowAppearance(isSelected: chevronStandsOnShownTab))
                .scaleEffect(showsChevron ? 1 : CrestMotion.entranceScale)
                .opacity(showsChevron ? 1 : 0)
                .frame(width: chevronWidth)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .browserIconCustomizationPopover(
                    BrowserIconCustomizationPresentation(
                        isPresented: interaction.isChoosingIcon,
                        title: "Split View Icon",
                        currentEmoji: configuration.emojiIcon,
                        showsReset: configuration.emojiIcon != nil,
                        resetTitle: "Use Stacked Icons",
                        setEmoji: interaction.setEmojiIcon,
                        reset: interaction.resetIcon
                    )
                )
        }
        .buttonStyle(.crestDisclosure)
        .modifier(
            BrowserPlatformRowAuxiliaryClickModifier(
                perform: configuration.canClose ? interaction.closeSplit : nil
            )
        )
        .accessibilityLabel(configuration.shownTitle)
        .accessibilityValue(BrowserChromeAccessibility.folderValue(isExpanded: false))
        .accessibilityHint("Lists this Split View's tabs")
        .accessibilityAddTraits(configuration.isPresented ? .isSelected : [])
        // A chevron that always shows is read where it stands, before the
        // tabs.
        .accessibilitySortPriority(metrics.alwaysShowsChevron ? 1 : 0)
        .browserSplitGroupDraggable(
            item: configuration.dragItem,
            members: configuration.members,
            favicons: configuration.context.favicons,
            placement: configuration.placement,
            folderID: configuration.folderID,
            reorder: configuration.reorderContext,
            showsOneRow: true,
            isEnabled: configuration.isAvailableForDisplay && configuration.capabilities.supportsOrganization,
            requiresSelectedSpace: true
        )
        .modifier(BrowserSidebarSplitGroupMenu(configuration: configuration, interaction: interaction))
        .allowsHitTesting(showsChevron)
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: showsChevron)
    }

    // MARK: - Actions - Layout

    /// The part each tab takes, where parts draw with insets of their own.
    private var share: BrowserSidebarSplitShare? {
        metrics.controlPartWidth == nil ? nil : BrowserSidebarSplitShare(fitsControl: partsFitControl)
    }

    /// The room kept for the chevron before the first tab, whose plate starts
    /// past it: past the folders around the split too, where those take more.
    /// None where the chevron stands in the first tab's inset, or while the
    /// sidebar picks.
    private var lane: CGFloat {
        guard metrics.chevronLane > 0, !configuration.context.isPicking else { return 0 }
        return max(metrics.chevronLane, folderIndent)
    }

    /// How far the first tab moves its favicon in past the folders around the
    /// split, which a lane has already done for it.
    private var firstTabIndent: CGFloat {
        lane > 0 ? 0 : folderIndent
    }

    private var showsChevron: Bool { metrics.alwaysShowsChevron || isPointerOverChevron }

    /// Whether the chevron stands on the selected plate of the first tab: where
    /// it has no lane of its own and the window shows that tab.
    private var chevronStandsOnShownTab: Bool {
        guard !metrics.alwaysShowsChevron, let first = configuration.members.first else { return false }
        return configuration.context.shows(first.id)
    }

    /// The width the chevron is pressed in: a whole touch target where it
    /// always shows, and otherwise the inset a tab keeps before its favicon.
    private var chevronWidth: CGFloat {
        metrics.alwaysShowsChevron
            ? configuration.capabilities.minimumHitTarget : configuration.tabRowMetrics.contentLeadingInset
    }

    /// Where a touch target round the chevron starts: at the sidebar's edge,
    /// in front of the split's own surface, moved in past the folders around
    /// the split only as far as the lane does not reach.
    private var chevronOffset: CGFloat {
        configuration.chevronIndent(past: folderIndent) - BrowserSidebarMetrics.layerInset
            - BrowserSidebarMetrics.containerPadding
    }

    /// How far into the row the pointer shows the chevron: through the first
    /// tab's favicon.
    private var chevronReach: CGFloat {
        folderIndent + chevronWidth + metrics.headerGlyphSize * 1.5
            * BrowserSidebarDensity(tabScale).contentScale
    }

    // MARK: - Actions - Opening

    /// Opens the split out into a list with a folder's own motion, unless the
    /// click ended a drag.
    private func open() {
        guard !configuration.sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
        withAnimation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion)) {
            interaction.toggleCollapse()
        }
    }
}

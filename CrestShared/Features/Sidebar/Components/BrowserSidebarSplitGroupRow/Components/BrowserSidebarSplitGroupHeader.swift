import SwiftUI

/// The group's own row over its listed tabs, standing as a folder's header
/// does: the stacked icons in the folder symbol's column, the title in a
/// folder title's font, and the same height. A chevron shows in the icons'
/// place under the pointer, and always before them in a touch sidebar. A click
/// puts the split back into one row, and a double click renames it.
///
/// It is also the only part of the split that belongs to the group rather
/// than to one of its tabs, so it carries the group's drag and its menu,
/// which holds "Separate All Tabs", behind the trailing ellipsis too. While the
/// sidebar picks, the circle that picks the split stands there.
struct BrowserSidebarSplitGroupHeader: View {
    let configuration: BrowserSidebarSplitGroupRowConfiguration
    let interaction: BrowserSidebarSplitGroupRowInteractionContext

    @Environment(\.sidebarRowContentIndent) private var folderIndent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var tabScale: Double { BrowserDeviceAppearanceStore.shared.tabSize }

    var body: some View {
        HStack(spacing: BrowserFolderLayout.headerSpacing) {
            if interaction.isRenaming {
                HStack(spacing: BrowserFolderLayout.headerSpacing) {
                    icon
                    BrowserSidebarNameField(
                        prompt: "Split View Name", draft: interaction.draftTitle, commit: interaction.commitTitle,
                        cancel: interaction.cancelTitleEditing
                    )
                    .accessibilityIdentifier("split-group-rename-field")
                    Spacer(minLength: CrestSpacing.small)
                }
            } else {
                Button(action: toggleCollapse) {
                    HStack(spacing: BrowserFolderLayout.headerSpacing) {
                        icon
                        BrowserSidebarSplitGroupTitle(configuration: configuration)
                        Spacer(minLength: CrestSpacing.small)
                    }
                    .frame(maxHeight: .infinity)
                    // A finger gets the split's padding too, as a folder's
                    // header does.
                    .contentShape(
                        Rectangle().inset(
                            by: configuration.capabilities.supportsTouch ? -BrowserFolderLayout.headerTouchReach : 0))
                }
                .buttonStyle(.crestDisclosure)
                #if os(macOS)
                    .simultaneousGesture(TapGesture(count: 2).onEnded(interaction.beginRenaming))
                #endif
                .modifier(
                    BrowserPlatformRowAuxiliaryClickModifier(
                        perform: configuration.canClose ? interaction.closeSplit : nil
                    )
                )
                .accessibilityLabel(configuration.shownTitle)
                .accessibilityValue(BrowserChromeAccessibility.folderValue(isExpanded: !configuration.isCompact))
                .accessibilityHint(
                    configuration.isCompact ? "Expands this Split View" : "Collapses this Split View",
                    isEnabled: configuration.fitsOneRow
                )
                .accessibilityAddTraits(configuration.isPresented ? .isSelected : [])
            }
            if configuration.context.isPicking {
                BrowserSplitPickButton(configuration: configuration)
            } else {
                actionsMenu
            }
        }
        .browserFolderHeaderLayout(
            metrics: headerMetrics, leadingInset: leadingInset,
            trailingInset: configuration.context.isPicking
                ? BrowserFolderLayout.headerTrailingInset(tabRowMetrics: configuration.tabRowMetrics) : nil
        )
        // The header stands at its own height. Where that height is only a
        // floor, as on a touch screen, the label that fills it would take
        // all the room the list offers, such as the rest of a short list's
        // screen.
        .fixedSize(horizontal: false, vertical: true)
        .modifier(
            BrowserSidebarDensityFont(scale: tabScale, supportsTouch: configuration.capabilities.supportsTouch)
        )
        // The separation a tab row keeps, as a folder's header does.
        .padding(
            .vertical,
            BrowserSidebarDensity.current.rowSeparation(
                hasBorders: BrowserDeviceAppearanceStore.shared.tabs.borders.bordersEveryTab) / 2
        )
        .contentShape(.rect)
        .browserSplitGroupDraggable(
            item: configuration.dragItem,
            members: configuration.members,
            favicons: configuration.context.favicons,
            placement: configuration.placement,
            folderID: configuration.folderID,
            reorder: configuration.reorderContext,
            isEnabled: configuration.isAvailableForDisplay && configuration.capabilities.supportsOrganization
                && !interaction.isRenaming,
            requiresSelectedSpace: true
        )
        .contextMenu {
            if configuration.capabilities.supportsOrganization, !configuration.context.isPicking {
                BrowserSidebarMenu(splitOf: configuration, interaction: interaction)
                    .onAppear {
                        configuration.sidebarInteraction.sidebarReorderState.yieldToCompetingInteraction()
                    }
            }
        }
    }

    private var headerMetrics: BrowserFolderHeaderMetrics {
        configuration.capabilities.savedFolderHeaderMetrics
    }

    /// Where the icons' column starts: the member favicons' own, past any
    /// folders around the split. A chevron that always shows starts its own
    /// column there instead, where it stood while the split was one row.
    private var leadingInset: CGFloat {
        configuration.metrics.alwaysShowsChevron
            ? configuration.chevronIndent(past: folderIndent) : configuration.headerLeadingInset + folderIndent
    }

    /// The symbol column: the stacked icons, with the chevron in their place
    /// or before them.
    private var icon: some View {
        BrowserSidebarSplitGroupDisclosure(
            configuration: configuration, glyphSize: chevronSize,
            iconWidth: (headerMetrics.iconWidth + 6) * BrowserSidebarDensity(tabScale).contentScale
        )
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

    /// The split's chevron: the size it has in one row where it stays on
    /// show, and otherwise sized to sit in the column the stacked icons fill.
    private var chevronSize: CGFloat {
        configuration.metrics.alwaysShowsChevron
            ? configuration.chevronSize
            : configuration.metrics.headerGlyphSize * 0.75 * BrowserSidebarDensity(tabScale).contentScale
    }

    /// The group's actions, the same ones its context menu holds.
    private var actionsMenu: some View {
        Menu {
            BrowserSidebarMenu(splitOf: configuration, interaction: interaction)
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: headerMetrics.iconWidth, height: headerMetrics.iconWidth)
                .contentShape(.rect)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .labelStyle(.titleAndIcon)
        .tint(.primary)
        .fixedSize()
        .accessibilityLabel("Split View actions")
        .disabled(!configuration.isAvailableForDisplay)
    }

    /// Opens or closes the split's tabs with a folder's own motion, unless
    /// the click ended a drag.
    private func toggleCollapse() {
        guard !configuration.sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
        withAnimation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion)) {
            interaction.toggleCollapse()
        }
    }
}

/// The split's title as a folder's reads: in the split's color where the
/// person tints folder titles, and bold while the split holds the shown tab
/// where every folder stays visible.
private struct BrowserSidebarSplitGroupTitle: View {
    let configuration: BrowserSidebarSplitGroupRowConfiguration

    @Environment(\.colorScheme) private var colorScheme
    private var tintsTitle: Bool { BrowserDeviceAppearanceStore.shared.folders.tintsTitle }
    private var alwaysVisible: Bool { BrowserDeviceAppearanceStore.shared.folders.alwaysVisible }

    var body: some View {
        Text(configuration.shownTitle)
            .foregroundStyle(
                tintsTitle
                    ? (configuration.tint ?? .folderDefault).folderInk(over: colorScheme).title.color
                    : .primary
            )
            .fontWeight(tintsTitle || (alwaysVisible && configuration.isPresented) ? .semibold : .regular)
            .lineLimit(1)
    }
}

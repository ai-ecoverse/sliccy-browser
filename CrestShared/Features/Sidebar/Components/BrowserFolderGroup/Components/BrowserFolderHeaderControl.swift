import SwiftUI

/// Renames in place: Return or focus loss commits, and Escape cancels. A
/// group's header shows its name alone, in small secondary text. Either kind
/// keeps a `…` button at its trailing edge that opens the folder's menu and,
/// while the folder holds something to close, a button beside it that
/// closes it all: a − on a saved folder and an archive box on a group or an
/// open folder. Both show on hover where a pointer can reveal them, and
/// always on a touch shell.
///
/// While the sidebar picks, a press on the header picks the folder with all it
/// holds, the folder's icon or the group's name opens and closes it, and the
/// folder's circle stands at the trailing edge.
struct BrowserFolderHeaderControl: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let configuration: BrowserFolderGroupConfiguration
    let interaction: BrowserFolderGroupInteractionContext

    private var folder: FolderStateModel { configuration.folder }
    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    private var appearance: BrowserDeviceAppearanceStore { BrowserDeviceAppearanceStore.shared }
    private var showsTabCounts: Bool { appearance[keyPath: folder.kind.showsTabCounts] }
    private var alwaysVisible: Bool { appearance[keyPath: folder.kind.showsHighlights] }
    private var tintsTitle: Bool { appearance[keyPath: folder.kind.tintsTitle] }
    private var textScale: Double { BrowserDeviceAppearanceStore.shared.tabSize }

    private var isEditing: Bool {
        interaction.editingFolderRequest.wrappedValue
            == configuration.folderRuntimeAssignment
    }

    var body: some View {
        Group {
            if isEditing {
                HStack(spacing: BrowserFolderLayout.headerSpacing) {
                    if folder.kind.showsArtwork {
                        Label {
                            nameField
                        } icon: {
                            folderIcon
                        }
                    } else {
                        nameField
                    }

                    Spacer(minLength: CrestSpacing.small)
                }
                .browserSavedFolderHeaderLayout(configuration: configuration)
            } else {
                Button {
                    guard !sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
                    guard !isPicking else {
                        BrowserSidebarPicks.press(.folder(folder.id), in: configuration.context)
                        return
                    }
                    // The folder reads the selection, so a click that moves it
                    // redraws the folder. Moved with the folder's own motion,
                    // that redraw carries the opening too, rather than drawing
                    // it at once with nothing animated.
                    withAnimation(CrestMotion.disclosure.unlessReducingMotion(reduceMotion)) {
                        configuration.browser.tabMultiSelection.click(
                            .folder(folder.id),
                            units: BrowserSidebarSelection.itemUnits(in: configuration.browser))
                    }
                    interaction.toggleExpansion()
                } label: {
                    HStack(spacing: BrowserFolderLayout.headerSpacing) {
                        if folder.kind.showsArtwork {
                            // A tab row's own label, so the title keeps the
                            // favicons' gap from the icon and starts where
                            // the tabs' titles do.
                            Label {
                                BrowserFolderHeaderTitle(
                                    folder: folder, context: configuration.context, tintsTitle: tintsTitle,
                                    emphasizesShownTab: alwaysVisible
                                )
                                .equatable()
                            } icon: {
                                folderIcon
                            }
                        } else {
                            BrowserGroupHeaderTitle(folder: folder, tintsTitle: tintsTitle)
                        }

                        Spacer(minLength: CrestSpacing.small)
                        if showsTabCounts {
                            BrowserFolderTabCount(folder: folder, space: configuration.context.space).equatable()
                                // Where the `…` button waits for hover, the count
                                // holds its place and gives way to it.
                                .frame(width: countSharesMenuSlot ? menuMetrics.controlSize.width : nil)
                                .opacity(countSharesMenuSlot && isMenuRevealed ? 0 : 1)
                        }
                        if menuMetrics.isAlwaysVisible, trailingControlCount > 0 {
                            // Room for the controls a touch shell always draws
                            // over the header, so the count sits beside them.
                            Color.clear.frame(width: trailingControlsWidth, height: 1)
                        }
                    }
                    .modifier(
                        BrowserSidebarTrailingControlClearance(
                            width: trailingControlsWidth, isActive: titleMeetsTrailingControls)
                    )
                    .browserSavedFolderHeaderLayout(configuration: configuration)
                    // A finger gets the folder's padding too, so a header
                    // shorter than a tab row still takes a whole row's touch.
                    .contentShape(
                        Rectangle().inset(by: capabilities.supportsTouch ? -BrowserFolderLayout.headerTouchReach : 0))
                }
                .buttonStyle(.crestDisclosure)
                // On the disclosure alone, so the `…` button beside it keeps
                // its own label.
                .accessibilityLabel(accessibilityLabel)
                .accessibilityValue(
                    BrowserChromeAccessibility.folderValue(isExpanded: interaction.isExpanded.wrappedValue)
                )
                .accessibilityHint(accessibilityHint, isEnabled: !isPicking)
                .overlay(alignment: .leading) {
                    if isPicking { disclosure }
                }
                .overlay(alignment: .trailing) {
                    HStack(spacing: 0) {
                        if isPicking {
                            BrowserTabPickButton(item: .folder(folder.id), context: configuration.context)
                        }
                        if showsCloseAll {
                            BrowserFolderCloseAllButton(
                                configuration: configuration, interaction: interaction, metrics: menuMetrics,
                                isRevealed: isMenuRevealed
                            )
                        }
                        if showsMenuButton {
                            BrowserFolderMenuButton(
                                configuration: configuration, interaction: interaction, metrics: menuMetrics,
                                isRevealed: isMenuRevealed
                            )
                        }
                    }
                    .padding(.trailing, configuration.headerTrailingInset)
                }
                .onHover { isHovering = $0 }
                // A folder being renamed shows no card.
                .browserTabPreviewSource(.folder(folder), in: configuration.context)
            }
        }
        .modifier(BrowserSidebarDensityFont(scale: textScale, supportsTouch: capabilities.supportsTouch))
    }

    /// Opens and closes the folder while the rest of its header picks it: over
    /// a folder's icon, or a group's name.
    private var disclosure: some View {
        Button {
            guard !sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
            interaction.toggleExpansion()
        } label: {
            Group {
                if folder.kind.showsArtwork {
                    folderIcon
                } else {
                    BrowserGroupHeaderTitle(folder: folder, tintsTitle: tintsTitle)
                }
            }
            .hidden()
            .padding(.leading, configuration.headerLeadingInset)
            .padding(.trailing, CrestSpacing.small)
            .frame(minWidth: menuMetrics.controlSize.width, maxHeight: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.trailing, trailingControlsWidth)
        .accessibilityLabel(accessibilityHint)
        .accessibilityValue(BrowserChromeAccessibility.folderValue(isExpanded: interaction.isExpanded.wrappedValue))
    }

    /// The folder's symbol in the tab rows' favicon column.
    private var folderIcon: some View {
        BrowserFolderIcon(
            folder: folder,
            isExpanded: interaction.isExpanded.wrappedValue,
            metrics: configuration.headerMetrics
        )
    }

    /// The field the folder is renamed in.
    private var nameField: some View {
        BrowserSidebarNameField(
            prompt: folder.kind.namePrompt, draft: interaction.draftTitle,
            commit: interaction.commitTitle, cancel: interaction.cancelTitleEditing
        )
        .modifier(BrowserFolderNameFieldFont(kind: folder.kind))
    }

    private var accessibilityLabel: LocalizedStringKey { folder.kind.spokenName(folder.shownTitle) }

    private var accessibilityHint: LocalizedStringKey {
        folder.kind.disclosureHint(isExpanded: interaction.isExpanded.wrappedValue)
    }

    /// Whether a press on the header picks the folder.
    private var isPicking: Bool { configuration.context.isPicking }

    /// Whether the header offers its menu as a button: wherever the shell
    /// organizes folders, as the context menu does, but while it picks.
    private var showsMenuButton: Bool { capabilities.supportsOrganization && !isPicking }

    /// The size and reveal rule a tab row's trailing control follows, so the
    /// header's matches it.
    private var menuMetrics: BrowserTabTrailingControlMetrics { capabilities.trailingControlMetrics }

    /// Whether the `…` button shows now.
    private var isMenuRevealed: Bool { menuMetrics.isRevealed(isHovering: isHovering) }

    /// Whether the tab count stands where the `…` button appears on hover,
    /// rather than beside a button that is always there.
    private var countSharesMenuSlot: Bool { showsMenuButton && !menuMetrics.isAlwaysVisible }

    /// Whether the header offers its close-all button now, which closes what
    /// the folder holds to close. Reading it observes the folder's pages.
    private var showsCloseAll: Bool {
        _ = configuration.residencyRevision
        return !isPicking && configuration.hasTabsToClose
    }

    /// How many controls stand at the header's trailing edge.
    private var trailingControlCount: Int {
        isPicking ? 1 : (showsMenuButton ? 1 : 0) + (showsCloseAll ? 1 : 0)
    }

    /// The width the trailing controls take together.
    private var trailingControlsWidth: CGFloat { menuMetrics.controlSize.width * CGFloat(trailingControlCount) }

    /// Whether the trailing controls show now over the end of the title. A
    /// tab count holds the `…` button's place, and controls that are always
    /// there have their own, but hover-revealed controls reach past a count
    /// when the close-all button stands beside the `…` button, and a button
    /// with no count beside it stands over a long enough name.
    private var titleMeetsTrailingControls: Bool {
        guard !menuMetrics.isAlwaysVisible, isMenuRevealed else { return false }
        return showsCloseAll || (showsMenuButton && !showsTabCounts)
    }
}

/// The button at a folder or group header's trailing edge that closes what
/// the folder holds to close and then closes the folder: a − on a saved
/// folder, whose tabs unload as a tab row's own − unloads its tab, and an
/// archive box on a group or an open folder, whose tabs go to the archive.
private struct BrowserFolderCloseAllButton: View {
    let configuration: BrowserFolderGroupConfiguration
    let interaction: BrowserFolderGroupInteractionContext
    let metrics: BrowserTabTrailingControlMetrics
    let isRevealed: Bool

    var body: some View {
        Button(action: interaction.closeAllTabs) {
            BrowserSidebarTabTrailingControlLabel(systemName: systemName, metrics: metrics)
        }
        .modifier(BrowserSidebarTabTrailingControlStyle(metrics: metrics))
        .contentShape(.rect)
        .opacity(isRevealed ? 1 : 0)
        .allowsHitTesting(isRevealed)
        .disabled(!configuration.isAvailableForDisplay)
        .accessibilityLabel(accessibilityLabel)
        .help(title)
    }

    /// Unload for a saved folder, whose tabs stay saved, and archive for a
    /// group's or an open folder's.
    private var unloads: Bool { configuration.folder.location.isDurable }

    private var systemName: String { unloads ? "minus" : "archivebox" }

    private var title: LocalizedStringKey { unloads ? "Unload All Tabs" : "Archive All Tabs" }

    private var accessibilityLabel: Text {
        let name = configuration.folder.shownTitle
        return unloads ? Text("Unload All Tabs in \(name)") : Text("Archive All Tabs in \(name)")
    }
}

/// The `…` button at a folder or group header's trailing edge, which opens
/// the same menu its context menu does.
private struct BrowserFolderMenuButton: View {
    let configuration: BrowserFolderGroupConfiguration
    let interaction: BrowserFolderGroupInteractionContext
    let metrics: BrowserTabTrailingControlMetrics
    let isRevealed: Bool

    var body: some View {
        Menu {
            BrowserSidebarMenu(folderOf: configuration, interaction: interaction)
        } label: {
            BrowserSidebarTabTrailingControlLabel(systemName: "ellipsis", metrics: metrics)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .modifier(BrowserSidebarTabTrailingControlStyle(metrics: metrics))
        .tint(.primary)
        .foregroundStyle(.secondary)
        .opacity(isRevealed ? 1 : 0)
        .allowsHitTesting(isRevealed)
        .disabled(!configuration.isAvailableForDisplay)
        .accessibilityLabel(title)
        .help(title)
    }

    private var title: LocalizedStringKey { configuration.folder.kind.actionsTitle }
}

/// The folder's title, in its color where the person asked for it, and bold
/// while the folder holds the shown tab where every folder stays visible. It
/// reads the folder's tabs only for that emphasis, so the rest of the header
/// redraws for neither.
private struct BrowserFolderHeaderTitle: View, @MainActor Equatable {
    let folder: FolderStateModel
    let context: BrowserSidebarListContext
    let tintsTitle: Bool
    let emphasizesShownTab: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(folder.shownTitle)
            .foregroundStyle(
                tintsTitle
                    ? folder.displayColor.folderInk(over: colorScheme).title.color
                    : .primary
            )
            .fontWeight(tintsTitle || holdsShownTab ? .semibold : .regular)
            .lineLimit(1)
    }

    private var holdsShownTab: Bool {
        guard emphasizesShownTab else { return false }
        return context.space.tabIDs(inFolder: folder.id).contains { context.shows($0) }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.folder === rhs.folder && lhs.context == rhs.context && lhs.tintsTitle == rhs.tintsTitle
            && lhs.emphasizesShownTab == rhs.emphasizesShownTab
    }
}

/// How many tabs the folder holds, however deep. It reads the folder's lists,
/// so a tab arriving or leaving redraws this count and not the header.
private struct BrowserFolderTabCount: View, Equatable {
    let folder: FolderStateModel
    let space: SpaceModel

    var body: some View {
        Text(space.sidebar.inside(folder.id).tabCount, format: .number)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.folder === rhs.folder && lhs.space === rhs.space
    }
}

/// A group's name keeps its own size while it is renamed; a folder's takes the
/// sidebar's.
private struct BrowserFolderNameFieldFont: ViewModifier {
    let kind: BrowserFolderKind

    func body(content: Content) -> some View {
        if kind.showsArtwork {
            content
        } else {
            content.modifier(BrowserGroupNameFont())
        }
    }
}

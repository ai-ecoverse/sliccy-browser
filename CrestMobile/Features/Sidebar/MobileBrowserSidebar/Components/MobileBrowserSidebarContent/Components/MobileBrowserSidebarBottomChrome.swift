import SwiftUI

struct MobileBrowserSidebarBottomChrome: View {
    /// The chrome's height: a capsule of touch targets with room above and
    /// below it.
    private static let height: CGFloat = 60

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @Environment(MobileOpenFolder.self) private var openFolder
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mobileSideArrangement) private var arrangement
    @Environment(\.mobileCardsHalf) private var cardsHalf
    let configuration: MobileBrowserSidebarContentConfiguration

    private var sidebarOnRight: Bool { BrowserDeviceAppearanceStore.shared.sidebarOnRight }

    var body: some View {
        if let arrangement {
            MobileLayoutSidebarFoot(arrangement: arrangement, pickBar: pickBar, bottomInset: bottomInset)
                .modifier(
                    SpaceForegroundBlend(
                        spaces: configuration.context.availableSpaces,
                        selectedSpaceID: configuration.context.browser.shownSpace?.id))
        } else if cardsHalf?.standsBelowPage == true {
            foldedPickBar
        } else if controlPlacement.movesControlsToToolbar {
            // The controls are toolbar items, so the chrome holds no room under
            // the tabs for them.
            Color.clear
                .frame(height: 0)
                .accessibilityHidden(true)
                .toolbar { toolbarItems }
                .mobileOrnamentInk()
                // The system's toolbar stands above an open tab group, whose
                // ground covers the controls anywhere else.
                .disabled(openFolder.isOpen)
        } else {
            capsule
        }
    }

    /// The controls as items in the side toolbar's bottom group, or along the
    /// top bar after the page's.
    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if let pickBar {
            pickBar.toolbarItems(placement: controlPlacement.spaceControlsPlacement)
        } else {
            if configuration.showsSidebarToggle {
                ToolbarItem(placement: controlPlacement.spaceControlsPlacement) { sidebarToggle }
                    .collapsing(at: .navigation)
            }
            if showsNewTab {
                ToolbarItem(placement: controlPlacement.spaceControlsPlacement) { newTabButton }
                    .collapsing(at: .newTab)
            }
            if showsSpaceActions {
                MobileSpaceActionButtons(
                    browser: configuration.context.browser,
                    pages: configuration.pages,
                    configuration: configuration.spaceActionsConfiguration
                )
                .toolbarItems(placement: controlPlacement.spaceControlsPlacement)
            }
        }
    }

    /// The buttons that act on what is picked, in place of the list's own
    /// while the shown Space's rows are picked.
    private var pickBar: MobileTabPickBar? {
        guard let list = configuration.shownListContext, list.isPicking else { return nil }
        return MobileTabPickBar(
            context: list, sidebarInteraction: configuration.context.sidebarInteraction,
            layoutDirection: layoutDirection)
    }

    /// What stands under the cards of a window that stands like a laptop. Its
    /// controls are in the row over them, so only the buttons that act on what
    /// is picked come here.
    private var foldedPickBar: some View {
        let pickBar = pickBar
        return VStack(spacing: 0) {
            if let pickBar {
                pickBar
                    .padding(.horizontal, CrestSpacing.medium)
                    .frame(height: Self.height)
                    .padding(.bottom, bottomInset)
                    .modifier(
                        SpaceForegroundBlend(
                            spaces: configuration.context.availableSpaces,
                            selectedSpaceID: configuration.context.browser.shownSpace?.id)
                    )
                    .transition(.opacity)
            }
        }
        .animation(CrestMotion.contentState.unlessReducingMotion(reduceMotion), value: pickBar != nil)
    }

    private var capsule: some View {
        let pickBar = pickBar
        return ZStack {
            if let pickBar {
                pickBar
                    .padding(.horizontal, CrestSpacing.medium)
                    .transition(.opacity)
            } else {
                controls
                    .transition(.opacity)
            }
        }
        .animation(CrestMotion.contentState.unlessReducingMotion(reduceMotion), value: pickBar != nil)
        .frame(height: Self.height)
        .modifier(
            SpaceForegroundBlend(
                spaces: configuration.context.availableSpaces,
                selectedSpaceID: configuration.context.browser.shownSpace?.id)
        )
        .padding(.bottom, bottomInset)
    }

    /// How far the controls stand off the sidebar's bottom edge: as far as the
    /// page beside a docked one does, or as a floating card's other chrome.
    private var bottomInset: CGFloat {
        guard configuration.sidebarIsDocked else { return MobileBrowserRootLayout.floatingSidebarBottomChromeInset }
        return configuration.reservesBottomChromeInset ? 0 : BrowserChromeLayout.pageFrameInset
    }

    private var sidebarToggle: some View {
        Button(action: configuration.toggleSidebar) {
            MobileSpaceUtilityButtonLabel(
                title: configuration.sidebarToggleAction.title,
                systemImage: sidebarOnRight ? "sidebar.right" : "sidebar.left")
        }
        .commandHelp(.toggleSidebar, titled: String(localized: configuration.sidebarToggleAction.title))
        .accessibilityLabel(Text(configuration.sidebarToggleAction.title))
        .accessibilityIdentifier(BrowserMobileAccessibilityID.sidebarToggle)
    }

    /// New Tab rides with the sidebar toggle, so a new tab is always a tap
    /// away whether or not the toggle is on.
    private var newTabButton: some View {
        MobileSpaceNewTabButton(
            browser: configuration.context.browser,
            spaceAccess: configuration.context.spaceAccess,
            openNewTab: configuration.openNewTab,
            reopen: configuration.context.utilityActions.restoreArchivedTab,
            showArchive: { configuration.spaceActionsConfiguration.openLibraryList(.archive) }
        )
    }

    /// Shown with the Space's own controls: a locked Space takes no new tab.
    private var showsNewTab: Bool {
        !holdsReservedSpace && showsSpaceActions
    }

    private var showsSpaceActions: Bool {
        configuration.context.browser.showsSelectedSpaceActions(
            accessController: configuration.context.spaceAccess)
    }

    /// The sidebar toggle and New Tab in a capsule of their own at the
    /// leading edge, and the Space's controls at the trailing edge. A sidebar
    /// too narrow for both keeps every control in one capsule, toggle and New
    /// Tab first, which narrows its buttons as the sidebar narrows further.
    @ViewBuilder
    private var controls: some View {
        if showsNewTab {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: CrestSpacing.small) {
                    leadingControls
                    Spacer(minLength: 0)
                    spaceActions { EmptyView() }
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, CrestSpacing.medium)

                HStack(spacing: 0) {
                    spaceActions { leadingButtons }
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
            }
            .transition(.opacity)
        } else {
            HStack(spacing: 0) {
                if configuration.showsSidebarToggle {
                    leadingControls
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, CrestSpacing.medium)
            .accessibilityHidden(!configuration.showsSidebarToggle)
        }
    }

    private var leadingControls: some View {
        HStack(spacing: 0) {
            leadingButtons
        }
        .buttonStyle(MobileSpaceUtilityButtonLabel.capsuleButtonStyle)
        .controlSize(.large)
        .padding(CrestSpacing.extraSmall)
        .glassEffect(.regular, in: .capsule)
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var leadingButtons: some View {
        if configuration.showsSidebarToggle {
            sidebarToggle
        }
        if showsNewTab {
            newTabButton
        }
    }

    private func spaceActions(@ViewBuilder leading: () -> some View) -> some View {
        MobileSpaceActions(
            browser: configuration.context.browser,
            pages: configuration.pages,
            configuration: configuration.spaceActionsConfiguration,
            leading: leading
        )
    }

    /// Whether the chrome only holds its reserved inset open, its controls
    /// being off screen.
    private var holdsReservedSpace: Bool {
        configuration.reservesBottomChromeInset && !configuration.showsBottomSpaceSwitcher
    }
}

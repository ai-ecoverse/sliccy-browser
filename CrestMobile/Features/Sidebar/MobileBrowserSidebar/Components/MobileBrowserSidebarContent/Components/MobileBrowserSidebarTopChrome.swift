import SwiftUI

struct MobileBrowserSidebarTopChrome: View {
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @Environment(\.mobileCardsHalf) private var cardsHalf
    @Environment(\.mobileCommands) private var commands
    let configuration: MobileBrowserSidebarContentConfiguration

    var body: some View {
        if configuration.utilityPresentationStyle == .inline, cardsHalf?.standsBelowPage == true {
            MobileFoldedControlsRow(configuration: configuration, port: navigationPort) {
                addressLine
            } pageActions: {
                pageActionsMenu(ink: .primary)
            }
        } else if configuration.utilityPresentationStyle == .inline {
            if controlPlacement.movesControlsToToolbar {
                // The strip's controls are toolbar items; the address field
                // leads, held off the sidebar's top edge as it is off its
                // sides, and clear of a visionOS window's rounder corner.
                Color.clear
                    .frame(
                        height: controlPlacement.standsInOrnament
                            ? CrestSpacing.extraLarge : BrowserSidebarMetrics.layerInset
                    )
                    .accessibilityHidden(true)
                    .toolbar { navigationToolbarItems }
                    .mobileOrnamentInk()
            } else {
                BrowserSidebarNavigationControls(
                    port: navigationPort,
                    capabilities: configuration.context.capabilities,
                    trailingAccessory: { pageActionsMenu() }
                )
            }

            addressLine
                .padding(.horizontal, BrowserSidebarMetrics.layerInset)
                .padding(.bottom, CrestSpacing.extraSmall)
        }
    }

    /// The address field, or the search of the Library that takes its place
    /// while the sidebar shows it.
    @ViewBuilder private var addressLine: some View {
        if let utilitySurface = configuration.context.utilityPresentation.surface {
            BrowserUtilitySearchToolbar(
                surface: utilitySurface,
                searchText: configuration.context.utilitySearchText,
                morphNamespace: configuration.compactChromeNamespace,
                morph: .utilitySearch(spaceID: selectedSpaceID)
            )
            .transition(.opacity.combined(with: .move(edge: .trailing)))
        } else {
            BrowserSidebarAddressField(configuration: addressConfiguration)
                .modifier(SurfaceToneAppearance())
        }
    }

    /// The strip's controls as items in the side toolbar's top group, or at
    /// the start of the top bar, in the strip's order.
    @ToolbarContentBuilder
    private var navigationToolbarItems: some ToolbarContent {
        ToolbarItem(placement: controlPlacement.pageControlsPlacement) {
            MobileHistoryToolbarControl(direction: .back, port: navigationPort)
        }
        .collapsing(at: .navigation)
        ToolbarItem(placement: controlPlacement.pageControlsPlacement) {
            MobileHistoryToolbarControl(direction: .forward, port: navigationPort)
        }
        .collapsing(at: .navigation)
        ToolbarItem(placement: controlPlacement.pageControlsPlacement) {
            // A system button, which the bar can stand on end; the strip's
            // reload control is a custom view the bar keeps horizontal.
            Button(
                navigationPort.isLoading() ? "Stop" : "Reload",
                systemImage: navigationPort.isLoading() ? "xmark" : "arrow.clockwise"
            ) { navigationPort.perform(.reloadOrStop) }
            .disabled(!navigationPort.hasActivePage())
            .contextMenu {
                if navigationPort.activeURL()?.isLocalDevelopmentAddress == true {
                    Group {
                        Button(
                            "Reload (Ignore Cache)",
                            systemImage: "arrow.trianglehead.2.clockwise.rotate.90"
                        ) { navigationPort.perform(.reloadFromOrigin) }
                        Button(
                            "Clear Cookies and Reload", systemImage: BrowsingDataCategory.siteData.symbol ?? "trash"
                        ) {
                            Task { await navigationPort.clearCookiesAndReload() }
                        }
                    }
                    .crestMenuActionLabelStyle()
                }
            }
            .accessibilityIdentifier(BrowserMobileAccessibilityID.reloadControl)
        }
        .collapsing(at: .navigation)
        ToolbarItem(placement: controlPlacement.pageControlsPlacement) {
            pageActionsMenu(isToolbarItem: true)
        }
        .collapsing(at: .pageActions)
        if controlPlacement.standsInOrnament, !configuration.sidebarIsPresented,
            let activateAddress = configuration.activateAddress
        {
            ToolbarItem(placement: controlPlacement.pageControlsPlacement) {
                MobileOrnamentAddressButton(
                    address: addressConfiguration.displayAddress, isSecure: addressConfiguration.isSecure,
                    open: activateAddress)
            }
        }
    }

    @ViewBuilder
    private func pageActionsMenu(isToolbarItem: Bool = false, ink: Color = .secondary) -> some View {
        if let pageActions = selectedPageActions,
            pageActions.isAvailable
        {
            MobilePageActionsMenu(
                browser: configuration.context.browser,
                pages: pageActions,
                systemImage: "ellipsis.circle",
                ink: ink,
                isToolbarItem: isToolbarItem
            )
            .font(CrestTypography.touchControlGlyph)
        } else {
            Button(
                "Page Actions",
                systemImage: "ellipsis.circle",
                action: {}
            )
            .disabled(true)
            .font(CrestTypography.touchControlGlyph)
        }
    }

    private var navigationPort: BrowserSidebarNavigationPort {
        BrowserSidebarNavigationPort(
            commands: commands,
            browser: configuration.context.browser,
            showHistory: { [context = configuration.context] in
                guard let space = context.browser.shownSpace else { return }
                context.chromeActions.presentHistory?(BrowserSpaceRuntimeAssignment(space: space))
            }
        )
    }

    /// `hasResidentPage` stays off: the compact field has no live-site controls
    /// to hand its leading slot, so the glyph there belongs to editing alone.
    private var addressConfiguration: BrowserSidebarAddressFieldConfiguration {
        BrowserSidebarAddressFieldConfiguration(
            text: configuration.address,
            isEditing: configuration.isAddressEditing,
            displayAddress: selectedPageActions?.activePage?.live.displayAddress
                ?? configuration.context.browser.shownTab?.displayAddress,
            isSecure: PageSecurity.isSecure(
                page: selectedPageActions?.activePage?.live,
                storedAddress: configuration.context.browser.shownTab?.url
            ),
            progress: selectedPageActions?.activePage?.estimatedProgress ?? 0,
            isLoading: selectedPageActions?.activePage?.live.isLoading == true,
            hasResidentPage: false,
            capabilities: configuration.context.capabilities,
            activate: configuration.activateAddress,
            submit: configuration.submitAddress,
            morphNamespace: configuration.compactChromeNamespace,
            spaceID: selectedSpaceID,
            spaceHasAddress: spaceHasAddress,
            commandPaletteHandoff: configuration.commandPaletteHandoff,
            ownAccent: configuration.context.browser.shownSpace?.settings.paint.primary
        )
    }

    private var selectedPageActions: MobileSelectedPageActionPort? {
        MobileSelectedPageActionPort(
            browser: configuration.context.browser,
            pages: configuration.pages,
            spaceAccess: configuration.context.spaceAccess
        )
    }

    /// Whether the selected Space's shown tab has an address of its own,
    /// rather than the prompt.
    private var spaceHasAddress: Bool {
        let browser = configuration.context.browser
        guard let tabID = browser.selectedTabID(in: selectedSpaceID) else { return false }
        return browser.spaceModel(selectedSpaceID)?.shownTab(tabID)?.url?.isEmpty == false
    }

    /// The chrome sits above the pager, so the field and the toolbar belong
    /// to the selected Space.
    private var selectedSpaceID: UUID {
        configuration.context.browser.selectedSpaceID
    }
}

import SwiftUI

/// The window's controls in one row over the open tabs, while iPhone Duo stands
/// like a laptop with its page on the half above. The address takes what the
/// buttons leave. Like the strip it stands in for, the row draws nothing behind
/// its buttons.
struct MobileFoldedControlsRow<Address: View, PageActions: View>: View {
    // MARK: - Static Variables

    private static var metrics: BrowserSidebarNavigationControlMetrics { .touch }

    // MARK: - Variables

    let configuration: MobileBrowserSidebarContentConfiguration
    let port: BrowserSidebarNavigationPort
    /// The address field, or the search of the Library while it is open.
    @ViewBuilder let address: Address
    @ViewBuilder let pageActions: PageActions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Whether the shown Space has controls of its own: a locked one takes no
    /// new tab.
    private var showsSpaceControls: Bool {
        configuration.context.browser.showsSelectedSpaceActions(accessController: configuration.context.spaceAccess)
    }

    /// Which controls are enabled, which fade as the strip's do.
    private var state: [Bool] { [port.canGoBack(), port.canGoForward(), port.hasActivePage(), showsSpaceControls] }

    var body: some View {
        HStack(spacing: Self.metrics.controlSpacing) {
            history(.back)
            history(.forward)
            address
                .frame(maxWidth: .infinity)
                .padding(.horizontal, CrestSpacing.extraSmall)
            reload
            pageActions
            if showsSpaceControls {
                spaceControls
                    .transition(.opacity)
            }
        }
        .contentTransition(.opacity)
        .animation(CrestMotion.controlState.unlessReducingMotion(reduceMotion), value: state)
        .labelStyle(.iconOnly)
        .buttonStyle(CrestChromeButtonStyle(controlSize: Self.metrics.controlSize))
        .padding(.horizontal, MobileBrowserRootLayout.displayEdgeMargin)
        .padding(.top, CrestSpacing.medium)
        .padding(.bottom, CrestSpacing.small)
    }

    // MARK: - Actions - Drawing

    private func history(_ direction: BrowserSidebarNavigationControl) -> some View {
        BrowserSidebarNavigationHistoryControl(direction: direction, port: port, metrics: Self.metrics)
    }

    private var reload: some View {
        BrowserReloadControl(
            isLoading: port.isLoading(),
            isDeveloperMode: port.activeURL()?.isLocalDevelopmentAddress == true,
            reloadOrStop: port.reloadOrStop,
            reload: port.reload,
            reloadFromOrigin: port.reloadFromOrigin,
            clearCookiesAndReload: port.clearCookiesAndReload,
            isEnabled: port.hasActivePage(),
            reloadControlSize: Self.metrics.controlSize,
            menuControlSize: Self.metrics.reloadMenuControlSize,
            symbolPointSize: Self.metrics.reloadSymbolPointSize
        )
    }

    private var spaceControls: some View {
        HStack(spacing: Self.metrics.controlSpacing) {
            MobileSpaceNewTabButton(
                browser: configuration.context.browser,
                spaceAccess: configuration.context.spaceAccess,
                openNewTab: configuration.openNewTab,
                reopen: configuration.context.utilityActions.restoreArchivedTab,
                showArchive: { configuration.spaceActionsConfiguration.openLibraryList(.archive) }
            )
            MobileSpaceActionButtons(
                browser: configuration.context.browser,
                pages: configuration.pages,
                configuration: configuration.spaceActionsConfiguration
            )
        }
        .buttonStyle(MobileSpaceUtilityButtonLabel.capsuleButtonStyle)
        .controlSize(.large)
        // The address gives up its room before these narrow.
        .fixedSize(horizontal: true, vertical: false)
    }
}

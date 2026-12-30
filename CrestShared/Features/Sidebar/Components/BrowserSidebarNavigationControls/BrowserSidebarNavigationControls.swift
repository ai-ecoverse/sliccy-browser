import SwiftUI

/// The sidebar's back, forward, and reload strip, on every shell.
///
/// Everything the strip needs from the page layer arrives through
/// `BrowserSidebarNavigationPort`, and everything about how it is drawn comes
/// from `BrowserInteractionCapabilities` — so the two shells share this strip
/// rather than a resemblance. What is left is a slot at either end: the
/// leading one beside the window's own buttons, as the sidebar toggle stands,
/// and the trailing one after reload, for a page menu or the Library.
struct BrowserSidebarNavigationControls<LeadingAccessory: View, TrailingAccessory: View>: View {
    private let port: BrowserSidebarNavigationPort
    private let capabilities: BrowserInteractionCapabilities
    /// Whether the strip shares its width with the window's own buttons, or
    /// nil for the sidebar's rule: beside them unless the sidebar is on the
    /// right. Along the top of a page the strip stands clear of them.
    private let besideWindowControls: Bool?
    /// Which accessories the strip makes room for as it fits.
    private let accessories: BrowserSidebarNavigationStripAccessories
    private let leadingAccessory: LeadingAccessory
    private let trailingAccessory: TrailingAccessory

    /// Back and forward both stay in the strip at every width, disabled
    /// while there is nowhere to go, so each keeps the place the reader
    /// learned. A narrow sidebar gives up the leading accessory first, then
    /// draws the strip narrower before it gives up anything after them.
    /// `accessories` says which of the two slots the strip makes room for;
    /// one it does not is drawn without taking part in the fitting.
    init(
        port: BrowserSidebarNavigationPort,
        capabilities: BrowserInteractionCapabilities,
        besideWindowControls: Bool? = nil,
        accessories: BrowserSidebarNavigationStripAccessories = .none,
        @ViewBuilder leadingAccessory: () -> LeadingAccessory = { EmptyView() },
        @ViewBuilder trailingAccessory: () -> TrailingAccessory = {
            EmptyView()
        }
    ) {
        self.port = port
        self.capabilities = capabilities
        self.besideWindowControls = besideWindowControls
        self.accessories = accessories
        self.leadingAccessory = leadingAccessory()
        self.trailingAccessory = trailingAccessory()
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The strip's width, which decides how its controls fit.
    @State private var width: CGFloat = .infinity

    var body: some View {
        strip
            // Each control fades between enabled and disabled rather than
            // flipping, on another tab or Space too. Reload fades to stop on
            // its own.
            .contentTransition(.opacity)
            .animation(CrestMotion.controlState.unlessReducingMotion(reduceMotion), value: state)
            .labelStyle(.iconOnly)
            .buttonStyle(
                CrestChromeButtonStyle(controlSize: metrics.controlSize)
            )
            .padding(.leading, metrics.leadingInset)
            .padding(.trailing, metrics.trailingInset)
            .padding(.vertical, verticalPadding)
            .modifier(
                BrowserSidebarNavigationControlBand(
                    height: metrics.barHeight,
                    growsWithContent: metrics.growsWithContent
                )
            )
            // With accessories to fit, the strip measures the width it is
            // given rather than its own, which overflows until it has fitted.
            .frame(
                minWidth: accessories == .none ? nil : 0,
                maxWidth: accessories == .none ? nil : .infinity,
                alignment: .trailing
            )
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }

    private var strip: some View {
        HStack(spacing: metrics.controlSpacing) {
            if fit.showsLeadingAccessory {
                leadingAccessory
                    .padding(.leading, leadingAccessoryPadding)
                    .transition(.opacity)
            }

            Spacer(minLength: metrics.leadingSpacerMinimum)

            BrowserSidebarNavigationHistoryControl(
                direction: .back,
                port: port,
                metrics: metrics
            )

            BrowserSidebarNavigationHistoryControl(
                direction: .forward,
                port: port,
                metrics: metrics
            )

            if fit.showsReload {
                BrowserReloadControl(
                    isLoading: port.isLoading(),
                    isDeveloperMode: fit.showsDeveloperMenu,
                    perform: port.perform,
                    clearCookiesAndReload: port.clearCookiesAndReload,
                    isEnabled: port.hasActivePage(),
                    reloadControlSize: metrics.controlSize,
                    menuControlSize: metrics.reloadMenuControlSize,
                    symbolPointSize: metrics.reloadSymbolPointSize
                )
            }

            trailingAccessory
        }
    }

    /// How the controls fit the strip's width beside the window's own,
    /// which sit beside the sidebar unless it is on the right.
    private var fit: BrowserSidebarNavigationStripFit {
        capabilities.navigationControlMetrics.fitting(
            width: width, includesDeveloperMenu: isDeveloperMode,
            besideWindowControls: isBesideWindowControls, accessories: accessories)
    }

    /// How far the leading accessory stands in from the strip's own inset.
    private var leadingAccessoryPadding: CGFloat {
        metrics.leadingAccessoryStart(besideWindowControls: isBesideWindowControls) - metrics.leadingInset
    }

    private var isBesideWindowControls: Bool {
        besideWindowControls ?? !BrowserDeviceAppearanceStore.shared.sidebarOnRight
    }

    private var isDeveloperMode: Bool {
        port.activeURL()?.isLocalDevelopmentAddress == true
    }

    /// Which controls are enabled: where history goes, and whether there is
    /// a page to reload.
    private var state: [Bool] {
        [port.canGoBack(), port.canGoForward(), port.hasActivePage(), fit.showsLeadingAccessory]
    }

    private var verticalPadding: CGFloat {
        dynamicTypeSize.isAccessibilitySize
            ? metrics.accessibilityVerticalPadding
            : 0
    }

    private var metrics: BrowserSidebarNavigationControlMetrics {
        fit.metrics
    }
}

import SwiftUI

/// The window's address bar along the top of a lone page while the address
/// bar is on top: the sidebar's navigation strip and the page's address field,
/// with equal room above and below them. In Developer Mode the developer
/// toolbar takes the address field's place in this row.
///
/// The sidebar draws the same two controls while the address bar is in the
/// sidebar, and changing placement moves them from one place to the other
/// (``BrowserWindowChromeMorph``). A split's
/// cards carry bars of their own instead, so the window hides this one while
/// its page shows a split. The bar's empty parts move the window, as the
/// sidebar's strip does.
struct BrowserWindowAddressBar: View {
    // MARK: - Static Variables

    /// How far the bar's controls stand in from the card's edges.
    private static let horizontalPadding: CGFloat = 8

    // MARK: - Variables

    let model: BrowserRootModel
    let space: SpaceModel
    let commandSurfaceNamespace: Namespace.ID
    /// Whether the bar takes presses now: it shows, and nothing over the page
    /// has the top of it.
    let acceptsInput: Bool

    @Environment(\.browserWindowCornerRadius) private var windowCornerRadius
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isLocked = model.spaceAccess.isLocked(space)
        let guardsTitleBarInput = acceptsInput && !isLocked
        HStack(spacing: BrowserPageBarMetrics.pageCard.spacing) {
            if showsSidebarToggle {
                sidebarToggle
            }
            BrowserSidebarNavigationControls(
                port: BrowserSidebarNavigationPort(
                    pages: model.pages, browser: model.browser,
                    showHistory: { model.chrome.presentUtility(.history) }),
                capabilities: BrowserInteractionCapabilities(),
                besideWindowControls: false
            )
            .fixedSize()
            BrowserPageBarFieldLayout(
                fieldMinimumWidth: BrowserPageBarMetrics.pageCard.fieldMinimumWidth,
                widthBeforeExtensions: BrowserPageBarMetrics.pageCard.widthBeforeExtensions,
                spacing: BrowserPageBarMetrics.pageCard.spacing
            ) {
                addressFieldSlot
                    .background {
                        if guardsTitleBarInput {
                            BrowserWindowTitleBarControlArea()
                                .accessibilityHidden(true)
                        }
                    }
                    // The field's area keeps the presses of everything in it.
                    .environment(\.guardsTitleBarInput, false)
                BrowserEngineToolbarAccessory(page: model.pages.activePage, space: space, browser: model.browser)
                    .background {
                        if guardsTitleBarInput {
                            BrowserWindowTitleBarControlArea()
                                .accessibilityHidden(true)
                        }
                    }
            }
            .layoutPriority(1)
        }
        .environment(\.guardsTitleBarInput, guardsTitleBarInput)
        .padding(.leading, insets.leading + Self.horizontalPadding + windowControlsClearance)
        .padding(.trailing, insets.trailing + Self.horizontalPadding)
        .frame(maxWidth: .infinity)
        .frame(height: BrowserPageBarMetrics.topSectionHeight)
        .modifier(SpacePagerColorScheme(spaces: model.browser.availableSpaces, shown: space))
        .modifier(SpaceForegroundBlend(spaces: model.browser.availableSpaces, selectedSpaceID: space.id))
        .modifier(BrowserLockedAddressBarBlur(isLocked: isLocked))
        .redacted(reason: isLocked ? .placeholder : [])
        .allowsHitTesting(!isLocked)
        .accessibilityHidden(isLocked)
        .background {
            // Only the bar's empty parts act as the title bar. Its controls
            // keep their own presses.
            BrowserWindowTitleBarSurface()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Address bar")
        .accessibilityIdentifier("window-address-bar")
    }

    /// Reserves the resting top-bar field frame so `pageBarFieldFrames`
    /// records the destination once rather than mutating on every flight frame
    /// of the sidebar-to-top matched-geometry morph.
    private var addressFieldSlot: some View {
        Color.clear
            .frame(height: BrowserChromeLayout.addressHeight)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                model.pageBarFieldFrames.registerWindowFrame(frame)
            }
            .onDisappear { model.pageBarFieldFrames.registerWindowFrame(nil) }
            .overlay {
                if let developerPage {
                    developerAddressBar(for: developerPage)
                } else {
                    addressField
                }
            }
    }

    private var developerPage: BrowserPage? {
        guard let tab = model.browser.shownTab, tab.surface == .webPage,
            !model.pages.isMirroringPage(for: tab.id),
            let page = model.pages.surfacePage(for: tab.id, in: space, accessController: model.spaceAccess),
            page.isDeveloperModeEnabled
        else { return nil }
        return page
    }

    private func developerAddressBar(for page: BrowserPage) -> some View {
        HStack(spacing: BrowserPageBarMetrics.pageCard.spacing) {
            if page.live.displayURL != nil {
                BrowserAddressSecurityButton(
                    page: page,
                    isSecure: PageSecurity.isSecure(page: page.live, storedAddress: model.browser.shownTab?.url)
                )
            }
            BrowserDeveloperToolbar(
                page: page, browser: model.browser, pages: model.pages,
                permissionCenter: model.pages.permissionCenter, isInWindowBar: true
            )
            .id(ObjectIdentifier(page))
            if page.credentialHeldSaveCandidate != nil {
                BrowserAddressSavePasswordButton(page: page)
            }
            if !model.browser.isDeleting(space.id), page.live.displayURL != nil {
                BrowserSiteControlButton(
                    configuration: BrowserSiteControlConfiguration(
                        page: page, space: space, selectedTabID: model.browser.selectedTabID(in: space.id),
                        presentationChanged: { model.chrome.utilityPresentation.setSiteControlPresented($0) },
                        contextMenuPresentationChanged: {
                            model.chrome.utilityPresentation.setSiteControlContextMenuPresented($0)
                        })
                )
            }
        }
    }

    /// The sidebar's own address field, reporting where it lies so the
    /// window's palette can drop out of it here.
    private var addressField: some View {
        SpaceSidebarAddressBand(
            space: space,
            offersSiteControls: !model.browser.isDeleting(space.id),
            selectedTabID: model.browser.selectedTabID(in: space.id),
            pages: model.pages,
            spaceAccess: model.spaceAccess,
            capabilities: BrowserInteractionCapabilities(),
            address: model.addressBinding,
            isAddressEditing: model.isAddressEditingBinding,
            addressSpaceID: { model.addressSpaceID },
            addressFocusRequest: model.chrome.addressFocusRequest,
            activateAddress: { model.chrome.openLocation(model.address) },
            submitAddress: model.submitAddress,
            commandSurfaceNamespace: commandSurfaceNamespace,
            commandPaletteHandoff: model.commandPaletteHandoff(reduceMotion: reduceMotion),
            siteControlPresentationChanged: {
                model.chrome.utilityPresentation.setSiteControlPresented($0)
            },
            siteControlContextMenuPresentationChanged: {
                model.chrome.utilityPresentation.setSiteControlContextMenuPresented($0)
            },
            horizontalInset: 0
        )
        .modifier(SurfaceToneAppearance())
    }

    private var sidebarToggle: some View {
        let action = model.sidebarPresentation.sidebarToggleAction
        return Button(
            action.title,
            systemImage: BrowserDeviceAppearanceStore.shared.sidebarOnRight ? "sidebar.right" : "sidebar.left"
        ) {
            model.toggleSidebar(reduceMotion: reduceMotion)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(CrestChromeButtonStyle(controlSize: BrowserPageBarMetrics.sidebarToggleSize))
        .help(action.title)
        .accessibilityIdentifier("window-address-bar-sidebar-toggle")
    }

    /// The window's frame around its page, which the card stands inside.
    private var insets: EdgeInsets {
        BrowserChromeAppearance.device(windowCornerRadius: nil).pageInsets(
            docked: model.sidebarPresentation.reservesSidebarWidth, direction: layoutDirection)
    }

    /// The sidebar's toggle shows here while the sidebar is not docked, so a
    /// hidden sidebar is a click away.
    private var showsSidebarToggle: Bool {
        !model.sidebarPresentation.reservesSidebarWidth
    }

    /// The room the bar leaves at its leading edge for the window's buttons
    /// where they stand over it. They stand there unless a sidebar docked on
    /// that edge holds them, and then the page, and the bar with it, starts
    /// at the window's own leading edge. A full-screen window has no corners
    /// and shows no buttons.
    private var windowControlsClearance: CGFloat {
        guard model.windowControlsStandOverPage(in: layoutDirection), windowCornerRadius != nil else { return 0 }
        return max(0, BrowserPageBarMetrics.windowControlsClearance - insets.leading - Self.horizontalPadding)
    }
}

/// Applies the locked-Space blur only while locked so unlocked address bars
/// never maintain an offscreen CoreAnimation blur pass.
private struct BrowserLockedAddressBarBlur: ViewModifier {
    let isLocked: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isLocked {
            content.blur(radius: BrowserSidebarMetrics.lockedSpaceBlurRadius)
        } else {
            content
        }
    }
}

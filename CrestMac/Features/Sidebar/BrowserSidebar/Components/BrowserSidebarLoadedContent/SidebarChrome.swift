import SwiftUI

/// The window's address and navigation stay in place while Space contents move
/// underneath. Their native field and popover identities belong to this leaf.
///
/// With the address bar on top the same strip and field stand along the top
/// of the page instead (``BrowserWindowAddressBar``), and this leaf keeps
/// only the strip under the window's buttons. Changing placement swaps the
/// two strips on a ``BrowserChromeMorphStage`` as the top bar arrives or
/// leaves, so Core Animation plays the move.
///
/// Either way the strip holds the sidebar toggle just beside the window's
/// buttons. The toggle is the first thing a narrow sidebar gives up, so it
/// never takes room from navigation.
struct SidebarChrome: View {
    // MARK: - Variables

    let context: BrowserSidebarContext
    let pages: BrowserPagePool
    let address: Binding<String>
    let isAddressEditing: Binding<Bool>
    /// The Space whose address `address` holds, read only where the field
    /// draws.
    var addressSpaceID: () -> UUID? = { nil }
    let addressFocusRequest: Int
    let activateAddress: () -> Void
    let submitAddress: () -> Void
    let commandSurfaceNamespace: Namespace.ID
    let commandPaletteHandoff: BrowserCommandPaletteHandoff
    let sidebarToggleAction: BrowserSidebarToggleAction
    let toggleSidebar: () -> Void
    /// Whether the sidebar is docked, where its strip lies under the window's
    /// buttons, rather than floating below the page cards' bars.
    var isDocked = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spacePagerPresentation) private var pagerPresentation
    @State private var heading = SpacePagerHeading()

    // MARK: - Actions - Presentation

    var body: some View {
        if let space = selectedSpace {
            let showsBarInPageCards = BrowserDeviceAppearanceStore.shared.addressBarPlacement.showsBarInPageCards
            let sidebarOnRight = BrowserDeviceAppearanceStore.shared.sidebarOnRight
            BrowserChromeMorphStage(
                key: showsBarInPageCards,
                travel: { barOnTop in
                    barOnTop ? .zero : BrowserWindowChromeMorph.sidebarTravel(towardTrailing: !sidebarOnRight)
                },
                spring: reduceMotion ? nil : CrestMotion.chromeSpring
            ) { barOnTop in
                strip(space, barOnTop: barOnTop, sidebarOnRight: sidebarOnRight)
            }
            .onAppear { heading.connect(pagerPresentation) }
            .onChange(of: pagerPresentation.map(ObjectIdentifier.init)) { _, _ in heading.connect(pagerPresentation) }
            .onDisappear { heading.disconnect() }
        }
    }

    /// The strip along the top of the sidebar for the address bar's place, in
    /// the colors of the Space it wears.
    private func strip(_ space: SpaceModel, barOnTop: Bool, sidebarOnRight: Bool) -> some View {
        let isLocked = context.spaceAccess.isLocked(worn(over: space))
        return VStack(spacing: 0) {
            if barOnTop {
                // The address bar stands along the top of the page, so the
                // strip under the window's buttons holds only the toggle,
                // and its empty parts move the window. A floating card hangs
                // below the top section, whose bar carries the toggle.
                accessoryStrip(sidebarOnRight: sidebarOnRight)
                    .environment(\.guardsTitleBarInput, !isLocked)
            } else {
                navigation(space)
                    .environment(\.guardsTitleBarInput, !isLocked)
                addressOrSearch(space)
            }
        }
        .modifier(SpaceColorScheme(branding: worn(over: space).settings.look))
        .modifier(SpaceForegroundBlend(spaces: context.availableSpaces, selectedSpaceID: space.id))
        .modifier(SidebarChromeLockedEffect(isLocked: isLocked))
        .allowsHitTesting(!isLocked)
        .accessibilityHidden(isLocked)
    }

    /// The Space the chrome wears over `selected`: the one the pager is on
    /// its way to, while it moves, so the field's and the buttons' colors turn
    /// with the slide rather than when it lands.
    private func worn(over selected: SpaceModel) -> SpaceModel {
        heading.spaceID.flatMap { id in context.availableSpaces.first { $0.id == id } } ?? selected
    }

    /// The navigation strip beside the window's buttons. The buttons stand at
    /// the strip's leading end on either side of the window, since they cross
    /// over with a sidebar on the right.
    private func navigation(_ space: SpaceModel) -> some View {
        BrowserSidebarNavigationControls(
            port: BrowserSidebarNavigationPort(
                pages: pages, browser: context.browser,
                showHistory: { [actions = context.chromeActions] in
                    actions.presentHistory(BrowserSpaceRuntimeAssignment(space: space))
                }),
            capabilities: context.capabilities,
            besideWindowControls: true,
            accessories: BrowserSidebarNavigationStripAccessories(leading: true, trailing: false),
            leadingAccessory: { sidebarToggle }
        )
        .modifier(BrowserWindowControlsCenterLine(bandCenterY: stripCenterY))
        .background {
            // Only the empty navigation-strip background acts as the
            // title bar. Controls and tab gestures keep their input.
            BrowserWindowTitleBarSurface()
        }
    }

    /// The address field under the navigation strip. The Library's search takes
    /// its place, as tall as it, so the pages under it keep their place while
    /// they slide.
    private func addressOrSearch(_ space: SpaceModel) -> some View {
        ZStack {
            if let surface = context.utilityPresentation.surface {
                librarySearch(surface, in: space)
                    .transition(.opacity)
            } else {
                // The field turns to the Space the pager is on its way to as
                // the slide sets off, as its colors do.
                addressBand(space)
                    .transition(.opacity)
            }
        }
        .animation(
            CrestMotion.spaceSwipe.unlessReducingMotion(reduceMotion),
            value: context.utilityPresentation.surface != nil
        )
    }

    /// The address field of the page the Space shows.
    private func addressBand(_ space: SpaceModel) -> some View {
        SpaceSidebarAddressBand(
            space: space,
            // A split's cards carry Site Controls in their own bars, where
            // each card's prompts stay whichever card has focus.
            offersSiteControls: !context.browser.isDeleting(space.id) && context.browser.cards(in: space).count < 2,
            selectedTabID: context.browser.selectedTabID(in: space.id),
            pages: pages,
            spaceAccess: context.spaceAccess,
            capabilities: context.capabilities,
            address: address,
            isAddressEditing: isAddressEditing,
            addressSpaceID: addressSpaceID,
            addressFocusRequest: addressFocusRequest,
            activateAddress: activateAddress,
            submitAddress: submitAddress,
            commandSurfaceNamespace: commandSurfaceNamespace,
            commandPaletteHandoff: commandPaletteHandoff,
            siteControlPresentationChanged: {
                context.utilityPresentation.setSiteControlPresented($0)
            },
            siteControlContextMenuPresentationChanged: {
                context.utilityPresentation.setSiteControlContextMenuPresented($0)
            }
        )
        .modifier(SurfaceToneAppearance())
    }

    /// The search of the Space's Library, led by the Space's crest and ending
    /// with the switch between rows and tiles.
    private func librarySearch(_ surface: BrowserUtilitySurface, in space: SpaceModel) -> some View {
        BrowserUtilitySearchToolbar(
            surface: surface,
            searchText: context.utilitySearchText,
            morphNamespace: commandSurfaceNamespace,
            morph: .utilitySearch(spaceID: space.id),
            space: space.identity,
            focusRequest: context.utilityPresentation.searchFocusRequest,
            consumeFocusRequest: { request, surface in
                guard !context.spaceAccess.isLocked(space) else { return false }
                return context.utilityPresentation.consumeSearchFocusRequest(request, for: surface)
            }
        )
        // In the field's own ink, as the address field is.
        .modifier(SurfaceToneAppearance())
        .padding(.horizontal, BrowserSidebarMetrics.layerInset)
    }

    /// In Top mode the docked strip holds the toggle beside the window's buttons.
    /// The floating card starts below the page toolbar, which carries its toggle.
    private func accessoryStrip(sidebarOnRight: Bool) -> some View {
        let metrics = context.capabilities.navigationControlMetrics
        return HStack(spacing: 0) {
            if isDocked {
                sidebarToggle
                    .padding(.leading, metrics.leadingAccessoryStart(besideWindowControls: !sidebarOnRight))
            }
            Spacer(minLength: 0)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(CrestChromeButtonStyle(controlSize: metrics.controlSize))
        .padding(.trailing, metrics.trailingInset)
        .frame(height: isDocked ? BrowserChromeLayout.sidebarTitlebarHeight : CrestSpacing.small)
        .modifier(BrowserWindowControlsCenterLine(bandCenterY: stripCenterY))
        .background { BrowserWindowTitleBarSurface() }
    }

    /// How far below the top of the sidebar the strip centres its controls,
    /// where the window's buttons stand at AppKit's own height: along the top
    /// of the docked sidebar. A floating card carries the window's buttons as
    /// far down as it hangs, so the strip keeps its place on the card. The
    /// strip under a bar on top holds the toggle only while docked.
    private var stripCenterY: CGFloat {
        BrowserChromeLayout.sidebarTitlebarHeight / 2
    }

    /// Hides the sidebar, or docks one floating over the page.
    private var sidebarToggle: some View {
        Button(
            String(localized: sidebarToggleAction.title),
            systemImage: BrowserDeviceAppearanceStore.shared.sidebarOnRight ? "sidebar.right" : "sidebar.left",
            action: toggleSidebar
        )
        .help(Text(sidebarToggleAction.title))
        .accessibilityIdentifier("browser-sidebar-toggle")
    }

    /// The Space the window shows, unless it is being deleted.
    private var selectedSpace: SpaceModel? {
        context.browser.shownSpace
    }
}

/// Applies blur and redaction only while a Space is locked so unlocked chrome
/// avoids an always-on filter wrapper.
private struct SidebarChromeLockedEffect: ViewModifier {
    // MARK: - Variables

    let isLocked: Bool

    // MARK: - Actions - Presentation

    @ViewBuilder
    func body(content: Content) -> some View {
        if isLocked {
            content
                .blur(radius: BrowserSidebarMetrics.lockedSpaceBlurRadius)
                .redacted(reason: .placeholder)
        } else {
            content
        }
    }
}

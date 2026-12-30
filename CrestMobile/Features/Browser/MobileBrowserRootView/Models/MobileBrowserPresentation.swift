import CoreGraphics

/// How much room a window has. A compact window shows one thing at a time:
/// its sidebar is the full-screen tab viewer, and the page comes up over it.
/// A regular window keeps its sidebar beside the page. Each size carries what
/// differs between the two, so the models and views that lay a window out ask
/// it instead of asking which one it is.
struct MobileBrowserPresentation: Equatable, Sendable {
    // MARK: - Static Variables

    /// The narrowest window that keeps its sidebar beside the page.
    static let regularMinimumWidth: CGFloat = 600

    /// The shortest phone window laid out as a regular one. An iPhone on its
    /// side is as wide as one but far shorter; iPhone Duo's inner display is
    /// taller than this whichever way it is held.
    static let regularMinimumPhoneHeight: CGFloat = 500

    static let compact: MobileBrowserPresentation = MobileBrowserPresentation(
        name: "compact",
        presentsPageOverTabViewer: true,
        overlayTopPadding: MobileBrowserRootLayout.compactOverlayTopPadding,
        selectsTab: { $0.presentPageFromTabViewer() },
        placesSidebarForTabViewer: { $0.dockRegularSidebar() },
        preparesForLockedSpace: { $0.keepLockedSpaceOverCompactPage() },
        adaptsNavigation: { _ in },
        togglesSidebar: { $0.toggleCompactSidebar(reduceMotion: $1) },
        // The list comes up where this window keeps its sidebar: in the
        // floating sidebar over the page, or as a sheet over the tab viewer.
        presentsList: { content, surface in
            MobileCompactSidebarRevealDestination.destination(
                sidebarPresentation: content.navigation.regularSidebarPresentation
            )
            .presentList(surface, in: content)
        },
        beginsNewTab: { content in
            content.model.beginCompactNewTab()
            content.isAddressEditing = false
            content.addressFocusRequest &+= 1
        },
        opensLocation: { content in
            if content.navigation.defersPageActivation {
                content.model.activateSelectedTab()
            }
            // A page's palette rises from the address bar; the Start Page
            // searches in its own field, and a page shown without the bar
            // edits its address in place.
            guard content.showsStartPage || !content.showsCompactPageToolbar else {
                content.navigation.showCompactToolbar()
                content.commandPaletteMode = .editLocation(content.address)
                return
            }
            Task { @MainActor in
                await Task.yield()
                content.isAddressEditing = true
                content.addressFocusRequest &+= 1
            }
        }
    )

    static let regular: MobileBrowserPresentation = MobileBrowserPresentation(
        name: "regular",
        presentsPageOverTabViewer: false,
        overlayTopPadding: MobileBrowserRootLayout.regularOverlayTopPadding,
        selectsTab: { _ in },
        placesSidebarForTabViewer: { _ in },
        preparesForLockedSpace: { $0.keepLockedSpaceBesidePage() },
        adaptsNavigation: { $0.leaveNarrowWidth() },
        togglesSidebar: { $0.toggleRegularSidebar(reduceMotion: $1) },
        // A docked sidebar shows the list where it stands, as cards on their
        // own half do; a hidden one floats in with it, and a window with none
        // takes it as a sheet.
        presentsList: { content, surface in
            if content.model.windowLayout.current?.libraryStandsAlone == true {
                return content.presentListSheet(surface)
            }
            content.showHiddenRegularSidebar()
            content.navigation.utilityPresentation.present(surface)
        },
        beginsNewTab: { content in
            // The Start Page searches in its own field; any other page opens
            // the overlay palette.
            if content.showsStartPage {
                content.focusStartPageCommandPalette()
            } else {
                content.commandPaletteMode = .newTab
                // The palette opens its tab only once the person picks what
                // it shows, so WebKit builds that tab's page meanwhile.
                content.model.pages.keepPageReady()
            }
        },
        // A docked sidebar holds the address where it stands; a hidden one
        // floats in with it, unless the window keeps its address elsewhere.
        opensLocation: { content in
            // One that would come back docked stays out of the way.
            if BrowserSidebarPresentation.revealed == .floating,
                content.model.windowLayout.current?.sidebarHoldsAddress != false
            {
                content.showHiddenRegularSidebar()
            }
            if content.showsStartPage {
                content.focusStartPageCommandPalette()
            } else {
                content.commandPaletteMode = .editLocation(content.address)
            }
        }
    )

    // MARK: - Variables

    let name: String

    /// Whether the window's sidebar is the full-screen tab viewer, with the
    /// page presented over it. A regular window instead keeps its sidebar
    /// beside the page, shows the overlay command palette and the window's
    /// atmosphere, and owns its sidebar's width and visibility.
    let presentsPageOverTabViewer: Bool

    /// How far below the top edge transient feedback floats.
    let overlayTopPadding: CGFloat

    private let selectsTab: @MainActor @Sendable (MobileBrowserNavigationState) -> Void
    private let placesSidebarForTabViewer: @MainActor @Sendable (MobileBrowserNavigationState) -> Void
    private let preparesForLockedSpace: @MainActor @Sendable (MobileBrowserNavigationState) -> Void
    private let adaptsNavigation: @MainActor @Sendable (MobileBrowserNavigationState) -> Void
    private let togglesSidebar: @MainActor @Sendable (MobileBrowserRootModel, Bool) -> Void
    private let presentsList: @MainActor @Sendable (MobileBrowserRootContent, BrowserUtilitySurface) -> Void
    private let beginsNewTab: @MainActor @Sendable (MobileBrowserRootContent) -> Void
    private let opensLocation: @MainActor @Sendable (MobileBrowserRootContent) -> Void

    /// How the window shows Settings.
    @MainActor
    var settingsStyle: MobileBrowserSettingsStyle {
        presentsPageOverTabViewer ? .sheet : .embedded
    }

    // MARK: - Initializers

    private init(
        name: String,
        presentsPageOverTabViewer: Bool,
        overlayTopPadding: CGFloat,
        selectsTab: @escaping @MainActor @Sendable (MobileBrowserNavigationState) -> Void,
        placesSidebarForTabViewer: @escaping @MainActor @Sendable (MobileBrowserNavigationState) -> Void,
        preparesForLockedSpace: @escaping @MainActor @Sendable (MobileBrowserNavigationState) -> Void,
        adaptsNavigation: @escaping @MainActor @Sendable (MobileBrowserNavigationState) -> Void,
        togglesSidebar: @escaping @MainActor @Sendable (MobileBrowserRootModel, Bool) -> Void,
        presentsList: @escaping @MainActor @Sendable (MobileBrowserRootContent, BrowserUtilitySurface) -> Void,
        beginsNewTab: @escaping @MainActor @Sendable (MobileBrowserRootContent) -> Void,
        opensLocation: @escaping @MainActor @Sendable (MobileBrowserRootContent) -> Void
    ) {
        self.name = name
        self.presentsPageOverTabViewer = presentsPageOverTabViewer
        self.overlayTopPadding = overlayTopPadding
        self.selectsTab = selectsTab
        self.placesSidebarForTabViewer = placesSidebarForTabViewer
        self.preparesForLockedSpace = preparesForLockedSpace
        self.adaptsNavigation = adaptsNavigation
        self.togglesSidebar = togglesSidebar
        self.presentsList = presentsList
        self.beginsNewTab = beginsNewTab
        self.opensLocation = opensLocation
    }

    // MARK: - Actions - Sizing

    /// The size a window with `availableSize` clear of the safe area is, the
    /// keyboard's room included.
    static func fitting(_ availableSize: CGSize, isPhone: Bool) -> MobileBrowserPresentation {
        guard availableSize.width >= regularMinimumWidth else { return .compact }
        return isPhone && availableSize.height < regularMinimumPhoneHeight ? .compact : .regular
    }

    // MARK: - Actions - Page

    /// Whether the page drops its frame. A narrow window's docked page fills
    /// the screen, so it always does; otherwise the person's preference says.
    func usesBorderlessPageFrame(
        preferenceIsEnabled: Bool,
        sidebarPresentation: BrowserSidebarPresentation
    ) -> Bool {
        if presentsPageOverTabViewer, sidebarPresentation == .docked {
            return true
        }
        return preferenceIsEnabled
    }

    /// Only a narrow window's docked, full-screen page uses WebKit's
    /// obscured-inset contract. Floating sidebars and a wide window's cards
    /// retain their safe area.
    func usesEdgeToEdgeWebViewport(sidebarPresentation: BrowserSidebarPresentation) -> Bool {
        presentsPageOverTabViewer && sidebarPresentation == .docked
    }

    // MARK: - Actions - Navigation

    /// Takes the window to the tab a row selection chose.
    @MainActor
    func selectTab(on navigation: MobileBrowserNavigationState) {
        selectsTab(navigation)
    }

    /// Settles the sidebar once the window shows its tab viewer.
    @MainActor
    func placeSidebarForTabViewer(on navigation: MobileBrowserNavigationState) {
        placesSidebarForTabViewer(navigation)
    }

    /// Keeps a locked Space's sidebar on screen in the placement the person
    /// is already in.
    @MainActor
    func prepareForLockedSpace(on navigation: MobileBrowserNavigationState) {
        preparesForLockedSpace(navigation)
    }

    /// Settles the window's navigation once it takes this size.
    @MainActor
    func adapt(_ navigation: MobileBrowserNavigationState) {
        adaptsNavigation(navigation)
    }

    // MARK: - Actions - Sidebar

    /// Whether selecting a tab puts the sidebar away: only a narrow window's
    /// floating sidebar, which would otherwise cover the page chosen in it.
    func dismissesSidebarOnTabSelection(
        sidebarPresentation: BrowserSidebarPresentation
    ) -> Bool {
        presentsPageOverTabViewer && sidebarPresentation == .floating
    }

    @MainActor
    func toggleSidebar(on model: MobileBrowserRootModel, reduceMotion: Bool) {
        togglesSidebar(model, reduceMotion)
    }

    // MARK: - Actions - Commands

    /// Brings one of the shown Space's lists up for a command: archive,
    /// history or downloads.
    @MainActor
    func presentList(_ surface: BrowserUtilitySurface, in content: MobileBrowserRootContent) {
        presentsList(content, surface)
    }

    @MainActor
    func beginNewTab(in content: MobileBrowserRootContent) {
        beginsNewTab(content)
    }

    @MainActor
    func openLocation(in content: MobileBrowserRootContent) {
        opensLocation(content)
    }

    // MARK: - Actions - Identity

    static func == (lhs: MobileBrowserPresentation, rhs: MobileBrowserPresentation) -> Bool {
        lhs.name == rhs.name
    }
}

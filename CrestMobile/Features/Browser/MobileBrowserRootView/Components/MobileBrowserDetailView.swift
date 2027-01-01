import SwiftUI

struct MobileBrowserDetailView: View {
    // MARK: - Types

    /// Where the compact bar's Tabs button lies, in global coordinates.
    struct TabsButtonFrame: PreferenceKey {
        static let defaultValue: CGRect? = nil

        static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
            value = value ?? nextValue()
        }
    }

    // MARK: - Variables

    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    @Binding var address: String
    @Binding var isAddressEditing: Bool
    let addressFocusRequest: Int
    let isCommandPalettePresented: Bool
    /// The window's commands, which the Start Page's palette offers once what
    /// is typed matches one.
    var commands: BrowserCommandPaletteCommandRegistry?
    let isCompact: Bool
    /// A compact window's size clear of its safe area, the keyboard's room
    /// included; a detail beside a sidebar never asks for it.
    var windowSize = CGSize.zero
    let obscuresSystemSafeAreas: Bool
    let showsCompactToolbar: Bool
    /// Whether the person hid the compact bar, which gives the page its room.
    let compactToolbarIsHidden: Bool
    /// Whether that bar is away by hand or because the page scrolled. The page
    /// is told of the first only, so nothing in it moves as it scrolls.
    var compactBarIsAway = false
    let handleWebContentInteraction: () -> Void
    let submitAddress: () -> Void
    let beginNewTab: () -> Void
    let showTabViewer: () -> Void
    let hideCompactToolbar: () -> Void
    let showCompactToolbar: () -> Void
    /// Shows the tab the address bar's swipe landed on.
    let showSwipedTab: (UUID) -> Void
    let compactTransitionEnded: (CGSize) -> Void
    var transientBrowsing: BrowserTransientBrowsingCoordinator?
    var didPromoteTransientPage: () -> Void = {}
    /// Opens History from the compact toolbar's history menus; a detail without
    /// that toolbar never calls it.
    var showHistory: () -> Void = {}
    /// Opens the Library on Downloads from the compact toolbar's downloads
    /// button; a detail without that toolbar never calls it.
    var showDownloads: () -> Void = {}
    /// The command palette that rises from the compact address bar, which a
    /// compact window shows there instead of over its page; nil where the bar
    /// edits in place.
    var paletteMode: Binding<BrowserCommandPaletteMode?>?
    /// Opens the palette, as Open Location does.
    var openLocation: (() -> Void)?
    /// Pulls out, docks and puts away the closed iPhone Duo's page toolbar; a
    /// detail on any other display never calls them.
    var togglePageToolbar: () -> Void = {}
    var togglePageToolbarDock: () -> Void = {}
    var putPageToolbarAway: () -> Void = {}
    /// Reopens a closed tab from that toolbar's New Tab button, and opens the
    /// Archive from there.
    var reopenClosedTab: (UUID, BrowserSpaceRuntimeAssignment) -> Void = { _, _ in }
    var showArchive: () -> Void = {}
    /// The window the compact bar stands in, or nil where the address stands
    /// alone.
    var barWindow: MobileBarContext.Window?
    /// The edge of the page the compact bar stands at.
    var barEdge = BarEdge.bottom
    /// The end of that window's top edge that holds buttons of its own, which
    /// a bar at its top keeps clear of, or nil for a window without any.
    var windowButtonsEdge: HorizontalEdge?
    /// Puts the compact bar away and brings it back as the page scrolls.
    var setScrollingHidBar: (Bool) -> Void = { _ in }
    /// The window of a phone on its side, whose bar is a column beside the
    /// page, or nil where the bar stands at the page's edge.
    var side: MobileSideWindow?

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlIsOn
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsOn
    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @Environment(\.mobileBrowserIsOnClosedDisplay) private var isOnClosedDisplay
    @Environment(\.scenePhase) private var scenePhase
    /// The page area's safe area, measured once here and handed as data to
    /// every page the area draws, the shown tab and the tabs the address
    /// bar's swipe slides in beside it, so each lays its page out alike.
    @State private var resolvedSafeAreaInsets = EdgeInsets()
    /// Whether the page area is taller than it is wide.
    @State private var isUpright = true
    /// The address bar's swipe through the shown Space's tabs, which moves
    /// the page area and the bar together.
    @State private var tabSwipe = MobileTabSwipe()
    /// How far down the window's own buttons reach.
    @State private var windowButtonsHeight: CGFloat = 0
    /// Whether the passwords band runs across the page's top.
    @State private var credentialBandShows = false
    /// Whether Site Controls show from the compact bar.
    @State private var siteControlsShow = false
    @State private var tabsButtonFrame: CGRect?
    /// The software keyboard as the system last showed it.
    @State private var keyboard = MobileSoftwareKeyboard.hidden
    /// The namespace in which the command palette grows out of the compact
    /// address bar.
    @Namespace private var compactPaletteNamespace

    var body: some View {
        let pageActions = MobileSelectedPageActionPort(
            browser: browser,
            pages: pages,
            spaceAccess: spaceAccess
        )
        let page = selectedSpaceIsLocked ? nil : pageActions?.activePage
        let pagePresentation = PagePresentation.of(browser.shownTab?.surface, page: page, restoresUnloaded: isCompact)
        let viewport = pageViewport
        let livePage = pagePresentation == .livePage ? page : nil
        let bar = barContext(pageActions: pageActions)
        MobileTabSwipeStage(swipe: tabSwipe, shownTabID: browser.shownTab?.id, shownLiveTabID: livePage?.tabID) {
            slot, isMoving in
            stagePage(
                slot, isMoving: isMoving, livePage: livePage, page: page, presentation: pagePresentation,
                viewport: viewport)
        }
        .clipShape(MobilePageBesideToolbar(strip: spaceStrip))
        // An edge to edge page slides by the display's whole width, not by the
        // part beside a side toolbar or the camera.
        .ignoresSafeArea(.container, edges: obscuresSystemSafeAreas ? .horizontal : [])
        // The bar's editor, the command palette or a page over this one has the
        // screen while it is open.
        .modifier(MobileCoveredContent(isCovered: isEditingBar || isCompactPaletteShown || transientPageCoversPage))
        .onChange(of: swipeShownTab, initial: true) { _, shown in
            tabSwipe.rest(
                beside: shown == nil
                    ? SwipeNeighborTabs(previousTabID: nil, nextTabID: nil) : browser.swipeNeighbors)
        }
        .onChange(of: splitNeighborIDs, initial: true) { _, neighbors in
            // A split's cards either side are kept loaded, so a swipe slides
            // them in live.
            for tabID in neighbors { pages.prepareResidentPage(for: tabID) }
        }
        // A Quick Window or the bar's editor has the screen, so the page under
        // it gives up the keyboard, as a new tab's Start Page would hold it
        // otherwise.
        .transformEnvironment(\.spaceContentIsInteractive) {
            [covered = transientBrowsing?.quickWindowRequest != nil || isEditingBar] isInteractive in
            if covered { isInteractive = false }
        }
        .overlay {
            if isCompact, let transientBrowsing {
                MobileTransientBrowsingOverlay(
                    browser: browser, pages: pages, coordinator: transientBrowsing,
                    spaceAccess: spaceAccess, didPromote: didPromoteTransientPage
                )
                // The Tabs button stands for every tab, so a card kept in the
                // background closes towards it.
                .environment(\.mobileBackgroundTabLandingFrame) { _, _ in tabsButtonFrame }
                // An edge to edge page runs on behind the status bar and under
                // the toolbars, so what dims it does too, while the card keeps
                // clear of them.
                .safeAreaPadding(.bottom, obscuresSystemSafeAreas ? cardRoomAboveBar : 0)
                .safeAreaPadding(.top, obscuresSystemSafeAreas ? cardRoomBelowBar : 0)
                .padding(dimmedInsets)
                .clipped()
                .padding(dimmedInsets.givenBack)
                .padding(.top, obscuresSystemSafeAreas ? 0 : viewport.topChromeHeight)
                .padding(.bottom, obscuresSystemSafeAreas ? 0 : viewport.bottomChromeHeight)
            }
        }
        .background(safeAreaProbe)
        // A compact window runs the credential band across the top of the
        // page; a wide one floats the panel over the page, under the field.
        .safeAreaInset(edge: .top, spacing: 0) {
            if let page, isCompact {
                VStack(spacing: 0) {
                    MobilePageCredentialChrome(page: page, browser: browser, hasRoomBesideField: false)
                }
                .onGeometryChange(for: Bool.self) { proxy in
                    proxy.size.height > 0
                } action: {
                    credentialBandShows = $0
                }
                // The band runs under a bar at the page's top.
                .padding(.top, credentialBandShows ? topBarRoom : 0)
                .onDisappear { credentialBandShows = false }
            }
        }
        .modifier(MobileRegularPageChrome(page: isCompact ? nil : page, browser: browser))
        .overlay {
            if let bar, isEditingBar {
                MobileBarEditorLayer(
                    bar: bar.bar, edge: barEdge, isWindow: !MobileBrowserRootContent.isPhone,
                    isUpright: windowSize.height >= windowSize.width, barRoom: max(topBarRoom, bottomBarRoom))
            }
        }
        .overlay {
            if let side, let bar {
                sideColumn(bar, beside: side)
            }
        }
        .overlay(alignment: barEdge == .top ? .top : .bottom) {
            if standingBarEdge != nil {
                if showsWholeBar {
                    wholeBar(bar, pageActions: pageActions)
                } else if !controlPlacement.movesControlsToToolbar {
                    startPageBar
                }
            }
        }
        .onPreferenceChange(MobileSiteControlsHoldsSidebarKey.self) { siteControlsShow = $0 }
        .onPreferenceChange(TabsButtonFrame.self) { tabsButtonFrame = $0 }
        .overlayPreferenceValue(MobileCompactCommandPaletteLayer.FieldAnchor.self) { anchor in
            if isCompact, let paletteMode {
                if isCompactPaletteShown, controlPlacement.pageRunsUnderToolbar || side != nil {
                    // The page under the toolbar, or beside the column's
                    // palette, closes it as the rest of it does.
                    BrowserPlatformCommandPaletteDismissLayer { paletteMode.wrappedValue = nil }
                        .ignoresSafeArea(.container, edges: .horizontal)
                }
                GeometryReader { proxy in
                    MobileCompactCommandPaletteLayer(
                        mode: paletteMode,
                        browser: browser,
                        didCommit: { pages.select() },
                        commands: commands,
                        isSourceAvailable: isPaletteSourceAvailable,
                        fieldFrame: side == nil ? anchor.map { proxy[$0] } : sidePaletteField(across: proxy.size),
                        edge: side == nil ? barEdge : .top,
                        morphNamespace: compactPaletteNamespace
                    )
                }
                .frame(maxWidth: side == nil ? .infinity : sidePaletteRoom)
                .frame(maxWidth: .infinity, alignment: side?.form.edge(in: layoutDirection).alignment ?? .center)
            }
        }
        .overlay(alignment: .bottom) {
            if isCompact, let page, page.isFindPresented {
                BrowserFindBar(port: BrowserFindPort(page: page), capabilities: capabilities, isPageActive: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, MobileBrowserChromeLayout.compactFindHorizontalPadding)
                    .padding(.bottom, compactPageBarBottomPadding)
                    .zIndex(2)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if isCompact, let page, page.elementPicker.isActive {
                BrowserElementPickerBar(picker: page.elementPicker)
                    .padding(.horizontal, MobileBrowserChromeLayout.compactFindHorizontalPadding)
                    .padding(.bottom, compactPageBarBottomPadding)
                    .zIndex(2)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .toolbar {
            if isCompact, showsCompactToolbar, controlPlacement.movesControlsToToolbar {
                compactToolbarItems(bar)
            }
            if isCompact, showsCompactToolbar, controlPlacement.holdsPageToolbar {
                MobileClosedDisplayToolbar(
                    context: bar?.clearingTheWay(by: putPageToolbarAway),
                    placement: controlPlacement,
                    isOnRight: sideToolbarIsOnRight,
                    pageIsCovered: transientPageCoversPage || isCompactPaletteShown,
                    toggle: togglePageToolbar,
                    toggleDock: togglePageToolbarDock
                )
            }
        }
        // A tab without a page counts as one with neither open, or changing
        // to it would fade the page left, over the next.
        .animation(
            CrestMotion.toolbar.unlessReducingMotion(reduceMotion),
            value: page?.isFindPresented == true
        )
        .animation(
            CrestMotion.toolbar.unlessReducingMotion(reduceMotion),
            value: page?.elementPicker.isActive == true
        )
        .animation(
            CrestMotion.toolbar.unlessReducingMotion(reduceMotion),
            value: barIsAway
        )
        .animation(
            CrestMotion.toolbar.unlessReducingMotion(reduceMotion),
            value: keyboardHidesToolbar
        )
        .animation(
            CrestMotion.toolbar.unlessReducingMotion(reduceMotion),
            value: keyboardHidesStartPageToolbar
        )
        .animation(
            CrestMotion.toolbar.unlessReducingMotion(reduceMotion),
            value: keyboardIsShown
        )
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) {
            keyboard = MobileSoftwareKeyboard(notification: $0)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboard = .hidden
        }
        .modifier(
            MobileBarScrollWatch(
                page: livePage, isOn: scrollingHidesBar, mayHide: { barMayHide(over: livePage) },
                setHidden: setScrollingHidBar))
    }

    /// One page of the swipe stage. A live page draws one way in every place,
    /// so the page a swipe slides in keeps its host as it becomes the shown
    /// tab. A tab a swipe landed on keeps the placeholder it slid in with
    /// behind it until its page has drawn.
    private func stagePage(
        _ slot: MobileTabSwipeStageSlot, isMoving: Bool, livePage: MobileBrowserPage?,
        page: MobileBrowserPage?, presentation pagePresentation: PagePresentation, viewport: MobileBrowserPageViewport
    ) -> some View {
        let slotPage = slot.place == 0 ? livePage : swipeNeighborPage(slot.tabID)
        // The stage took the side safe area away. A live page stands clear of
        // it by its own frame; anything else keeps clear of it here.
        let sideInsets = obscuresSystemSafeAreas ? sideSafeAreaInsets : EdgeInsets()
        // What is no live page keeps clear of a bar at the top here too.
        let surfaceInsets = EdgeInsets(
            top: coveredTopRoom, leading: sideInsets.leading, bottom: 0, trailing: sideInsets.trailing)
        return Group {
            if let slotPage {
                MobileBrowserLivePageView(
                    page: slotPage,
                    viewport: viewport,
                    isActive: slot.place == 0 && pages.activePage === slotPage,
                    handleInteraction: slot.place == 0 ? handleWebContentInteraction : nil,
                    hidesFromAccessibility: slot.place != 0
                )
            } else if slot.place != 0 {
                if isMoving, let tabID = slot.tabID {
                    swipePlaceholder(of: tabID, viewport: viewport)
                }
            } else if selectedSpaceIsLocked {
                unloadedPageSurface
            } else {
                shownSurface(page: page, presentation: pagePresentation, viewport: viewport)
            }
        }
        .background {
            if slot.place == 0, let tabID = slot.tabID, tabID == tabSwipe.landedTabID, !selectedSpaceIsLocked,
                !hasDrawn(livePage)
            {
                swipePlaceholder(of: tabID, viewport: viewport)
                    .safeAreaPadding(slotPage == nil ? EdgeInsets() : surfaceInsets)
            }
        }
        .background {
            // A live page tells of its own touches. Anything else in its place
            // puts the toolbar away from here.
            if slot.place == 0, livePage == nil, controlPlacement.showsPageTools,
                controlPlacement.pageRunsUnderToolbar
            {
                Color.clear.modifier(BrowserPlatformObservedTapModifier { putPageToolbarAway() })
            }
        }
        .safeAreaPadding(slotPage == nil ? surfaceInsets : EdgeInsets())
        // The page's own color stays off the strip too, so none of it comes
        // between two pages as a swipe slides them.
        .clipShape(MobilePageBesideToolbar(strip: spaceStrip))
    }

    /// What the shown tab shows when it shows no live page.
    @ViewBuilder
    private func shownSurface(
        page: MobileBrowserPage?, presentation pagePresentation: PagePresentation, viewport: MobileBrowserPageViewport
    ) -> some View {
        switch pagePresentation {
        case .nativeContent:
            if let tab = browser.shownTab, let space = browser.shownSpace {
                BrowserNativeTabHost(tab: tab, space: space, bottomChromeHeight: viewport.bottomChromeHeight)
            }
        case .unloaded:
            unloadedPageSurface
        case .noSelection, .startPage:
            if let space = browser.shownSpace {
                BrowserStartPage(
                    browser: browser,
                    space: space,
                    isPrivateBrowsing: browser.isPrivateBrowsing,
                    selectedTabID: browser.shownTab?.id,
                    isSourceAvailable: isPaletteSourceAvailable,
                    isCommandPaletteObscured: isCommandPalettePresented,
                    layout: isCompact ? .mobileCompactPage : .mobileRegularPage,
                    focusRequest: addressFocusRequest,
                    headerColorScheme: startPageHeaderColorScheme,
                    emptySelectionActions: emptySelectionPaletteActions,
                    commands: commands,
                    endEditing: endStartPageEditing,
                    didCommitPalettePick: {
                        endStartPageEditing()
                        pages.select()
                    }
                )
                .onChange(of: isCompact, initial: true) { _, compact in
                    if compact { address = "" }
                }
                .onChange(of: readyPageProfileID(for: pagePresentation, in: space), initial: true) { _, profileID in
                    if profileID != nil { pages.keepPageReady() }
                }
            } else {
                unloadedPageSurface
            }
        case .navigationFailure:
            if let page, let failure = page.live.failure {
                BrowserNavigationFailureView(
                    failure: failure,
                    layout: isCompact ? .compact : .regular,
                    canGoBack: page.canReturnFromNavigationFailure,
                    canProceed: page.canProceedAfterCertificateFailure,
                    retry: page.retryAfterNavigationFailure,
                    goBack: page.returnFromNavigationFailure,
                    proceed: page.proceedAfterCertificateFailure
                )
            } else {
                unloadedPageSurface
            }
        case .automaticRestore:
            unloadedPageSurface
                .onAppear {
                    restoreSelectedTab()
                }
        default:
            unloadedPageSurface
        }
    }

    /// What the page area's safe area is, measured clear of the keyboard.
    ///
    /// The probe ignores the keyboard region deliberately. SwiftUI spells
    /// keyboard avoidance as a safe area, so a probe that read it would report
    /// the keyboard's height as page chrome, and `MobileBrowserWebHostView`
    /// would inset the page by it a second time — on top of the shortening
    /// SwiftUI has already done — leaving the page laid out in a fraction of
    /// the web view with a dead band beneath it. What the page owes the
    /// keyboard is already paid by the layout; what it owes the window is what
    /// this measures.
    private var safeAreaProbe: some View {
        Color.clear
            .onGeometryChange(for: EdgeInsets.self) { proxy in
                proxy.safeAreaInsets
            } action: { insets in
                resolvedSafeAreaInsets = insets
            }
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.size.height > proxy.size.width
            } action: {
                isUpright = $0
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .background {
                // The window's corner is measured from the window's own edge.
                Color.clear
                    .onGeometryChange(for: CGFloat.self) { [windowButtonsEdge] proxy in
                        let corners = proxy.containerCornerInsets
                        return (windowButtonsEdge == .trailing ? corners.topTrailing : corners.topLeading).height
                    } action: {
                        windowButtonsHeight = $0
                    }
                    .ignoresSafeArea()
            }
            .accessibilityHidden(true)
    }

    private var compactDownloadsAccess: MobileDownloadsMenuAccess? {
        guard isCompact, let space = browser.shownSpace, !spaceAccess.isLocked(space) else { return nil }
        let items = pages.downloadCenter.items(for: space.profileID)
        return MobileDownloadsMenuAccess(
            newItemCount: pages.downloadCenter
                .unacknowledgedItems(for: space.profileID).count,
            activeProgress: items.notificationProgress,
            open: presentCompactDownloads
        )
    }

    private func presentCompactDownloads() {
        showDownloads()
    }

    /// The bar's buttons where they move to the system's toolbars: the ones
    /// that act on the page at the top, the way to other tabs at the bottom,
    /// and the address left over the page.
    @ToolbarContentBuilder
    private func compactToolbarItems(_ bar: MobileBarContext?) -> some ToolbarContent {
        if let bar {
            let runsDown = controlPlacement.runsDownSide
            let page = MobileBarMoves.Toolbar(pieces: bar.pagePieces, runsDown: runsDown)
            let tabs = MobileBarMoves.Toolbar(pieces: bar.tabPieces, runsDown: runsDown)
            ForEach(page.pieces, id: \.self) { piece in
                ToolbarItem(placement: .topBarTrailing) {
                    MobileBarToolbarPiece(piece: piece, context: bar, toolbar: page)
                }
            }
            ForEach(tabs.pieces, id: \.self) { piece in
                ToolbarItem(placement: .bottomBar) {
                    MobileBarToolbarPiece(piece: piece, context: bar, toolbar: tabs)
                }
            }
        }
    }

    /// The one viewport both paths render with.
    ///
    /// The selected tab on its own and every card of its group are handed this
    /// same value, which is what makes a grouped tab render exactly like the
    /// plain tab it is.
    private var pageViewport: MobileBrowserPageViewport {
        var safeAreaInsets = MobileBrowserPageViewport.systemSafeAreaInsets(
            resolvedSafeAreaInsets,
            layoutDirection: layoutDirection
        )
        var strip: CGFloat = 0
        if isCompact, windowButtonsEdge != nil, obscuresSystemSafeAreas {
            // The page starts under a strip as tall as the window's buttons,
            // which a bar at its top stands in with them.
            strip = max(0, windowButtonsHeight - safeAreaInsets.top)
            safeAreaInsets.top += strip
        }
        return MobileBrowserPageViewport(
            obscuresSystemSafeAreas: obscuresSystemSafeAreas,
            systemSafeAreaInsets: safeAreaInsets,
            barEdge: coveredTopRoom > 0 || standingBarEdge == .bottom ? barEdge : nil,
            topChromeHeight: max(0, coveredTopRoom - strip),
            topBarOffset: controlPlacement.topBarExtraPadding - strip,
            bottomChromeHeight: bottomBarRoom,
            runsUnderSideToolbar: controlPlacement.pageRunsUnderToolbar
        )
    }

    /// The room the side toolbar or the camera takes beside the page.
    private var sideSafeAreaInsets: EdgeInsets {
        EdgeInsets(
            top: 0, leading: resolvedSafeAreaInsets.leading, bottom: 0, trailing: resolvedSafeAreaInsets.trailing)
    }

    /// The part of the page a side toolbar stands over, which has no safe area
    /// for a page beside the toolbar.
    private var coveredSideInsets: EdgeInsets {
        controlPlacement.pageRunsUnderToolbar ? sideSafeAreaInsets : EdgeInsets()
    }

    /// The strip beside the page that a docked toolbar has on the closed iPhone
    /// Duo, which shows the Space's theme from behind the page.
    private var spaceStrip: EdgeInsets {
        isCompact && isOnClosedDisplay && obscuresSystemSafeAreas && controlPlacement.pageStandsBesideToolbar
            ? sideSafeAreaInsets : EdgeInsets()
    }

    /// How far past its safe area what dims an edge to edge page reaches: to
    /// the display's edges, or to a side toolbar the page stands beside.
    private var dimmedInsets: EdgeInsets {
        guard obscuresSystemSafeAreas else { return EdgeInsets() }
        let sides = controlPlacement.movesControlsToToolbar ? coveredSideInsets : sideSafeAreaInsets
        return EdgeInsets(
            top: resolvedSafeAreaInsets.top, leading: sides.leading, bottom: resolvedSafeAreaInsets.bottom,
            trailing: sides.trailing)
    }

    /// Lets the bar at the page's bottom run the display's whole width where
    /// the page does. On its side the column reaches the bar's row, and the
    /// palette keeps clear of the column, so the bar does too.
    private var bottomBarOutsets: EdgeInsets {
        barEdge == .bottom && isUpright && !isCompactPaletteShown ? coveredSideInsets.givenBack : EdgeInsets()
    }

    /// Whether the side toolbar stands at the display's right.
    private var sideToolbarIsOnRight: Bool {
        (resolvedSafeAreaInsets.trailing > resolvedSafeAreaInsets.leading) == (layoutDirection == .leftToRight)
    }

    /// Whether a Peek or a Quick Window covers the shown page.
    private var transientPageCoversPage: Bool {
        transientBrowsing?.coversShownPage(in: browser) ?? false
    }

    /// The cards beside the shown one in its split, on a phone, where a split
    /// shows one card at a time and the address bar's swipe slides the next
    /// one in. None in a locked Space, whose pages are put away.
    private var splitNeighborIDs: [UUID] {
        guard isCompact, let space = browser.shownSpace, !spaceAccess.isLocked(space),
            let shown = browser.shownTab?.id
        else { return [] }
        let members = browser.cards(in: space).map(\.id)
        guard let index = members.firstIndex(of: shown) else { return [] }
        return [index - 1, index + 1].filter(members.indices.contains).map { members[$0] }
    }

    /// The tab the address bar's swipe moves from, on a phone with the bar
    /// on show; nil where there is no swipe to make ready for.
    private var swipeShownTab: UUID? {
        guard isCompact, showsCompactToolbar, !selectedSpaceIsLocked else { return nil }
        return browser.shownTab?.id
    }

    /// The page a neighbour of the shown tab keeps in memory, drawn, for the
    /// address bar's swipe to slide in.
    private func swipeNeighborPage(_ tabID: UUID?) -> MobileBrowserPage? {
        guard let tabID, let page = pages.swipePreviewPage(for: tabID), hasDrawn(page) else { return nil }
        return page
    }

    /// Whether `page` has drawn content of its own, so nothing need stand in
    /// for it.
    private func hasDrawn(_ page: MobileBrowserPage?) -> Bool {
        page.map {
            BrowserPageSurfacePresentation.revealsWebContent(
                committedNavigationCount: $0.committedNavigationCount, showsWarning: $0.showsFraudWarning)
        } ?? false
    }

    /// What a neighbour with no page in memory shows as the swipe slides it in.
    @ViewBuilder
    private func swipePlaceholder(of tabID: UUID, viewport: MobileBrowserPageViewport) -> some View {
        if let space = browser.shownSpace, let tab = space.shownTab(tabID) {
            MobileTabSwipePlaceholder(
                tab: tab,
                space: space,
                favicons: browser.core.state.favicons,
                bottomChromeHeight: viewport.bottomChromeHeight
            )
        }
    }

    /// The appearance the start page's header reads its text tone from.
    ///
    /// Touch draws that header over the Space's branding, so the text follows
    /// the branding rather than the system appearance. Without a Space there is
    /// no brand to follow and the header inherits the environment's appearance.
    private var startPageHeaderColorScheme: ColorScheme? {
        browser.shownSpace?.settings.paint.colorScheme(over: colorScheme)
    }

    /// The profile WebKit builds a page ahead for while this window is in
    /// front with a wide Start Page and no tab behind it, which opens a tab
    /// only for its pick. Coming back from the background, which let that
    /// page go, asks for it again.
    private func readyPageProfileID(for pagePresentation: PagePresentation, in space: SpaceModel) -> UUID? {
        !isCompact && pagePresentation == .noSelection && scenePhase == .active ? space.profileID : nil
    }

    private var unloadedPageSurface: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    // MARK: - Actions - Bar

    /// The bar's buttons and what they act on, or nil until the core has a bar
    /// and the window a size.
    private func barContext(pageActions: MobileSelectedPageActionPort?) -> MobileBarContext? {
        guard isCompact, showsCompactToolbar, windowSize.width > 0, let barWindow,
            let fitted = barWindow.bar.fitted(barFacts)
        else { return nil }
        return MobileBarContext(
            window: barWindow,
            fitted: fitted,
            showsColumn: controlPlacement.holdsPageToolbar && controlPlacement.showsPageTools,
            browser: browser,
            spaceAccess: spaceAccess,
            pageActions: pageActions,
            downloads: compactDownloadsAccess,
            showTabViewer: showTabViewer,
            showHistory: showHistory,
            beginNewTab: beginNewTab,
            hideToolbar: hideCompactToolbar,
            reopenClosedTab: reopenClosedTab,
            showArchive: showArchive
        )
    }

    /// The room the bar has, from sizes the window already knows, so the bar
    /// never opens one way and then corrects itself.
    private var barFacts: BarFacts {
        var width = windowSize.width - 2 * MobileBrowserChromeLayout.compactToolbarHorizontalPadding
        if barEdge == .top {
            width -= windowButtonsEdge == nil ? 0 : MobileBrowserChromeLayout.windowButtonsRoom
        } else if isUpright {
            width += coveredSideInsets.leading + coveredSideInsets.trailing
        }
        if controlPlacement.movesControlsToToolbar {
            // The buttons stand in toolbars of the system's, which have the
            // window's height to themselves.
            width += windowSize.height
        }
        return BarFacts(
            rowWidth: Double(width),
            textScale: MobileCompactAddressBar.textScale(at: textSize),
            // The bar is arranged as it is for a page of its own.
            splitRoom: isEditingBar
                ? 0 : Double(MobileSplitBubbleBar<EmptyView>.restingRoom(for: browser.shownCards.count)),
            columnRoom: controlPlacement.holdsPageToolbar ? MobileBrowserChromeLayout.closedDisplayColumnRoom : 0,
            sideRoom: side == nil ? nil : MobileSideLayout.places
        )
    }

    /// The edge of the page the bar stands at, or nil where there is no bar or
    /// it is a column beside the page.
    private var standingBarEdge: BarEdge? { isCompact && showsCompactToolbar && side == nil ? barEdge : nil }

    /// Whether the bar's editor is open over the page.
    private var isEditingBar: Bool { isCompact && barWindow?.bar.editing.isActive == true }

    /// Whether the whole bar shows. The Start Page's field is its address, so
    /// it keeps only the way back to the tabs, except while its bar is edited.
    private var showsWholeBar: Bool { isEditingBar || !isOnStartPage }

    /// Whether the bar has shrunk to the site's name. It shows in full while
    /// it is edited and while a site waits for an answer it asks for there.
    private var barIsAway: Bool {
        compactBarIsAway && !isEditingBar && pages.activePage?.sitePermissionRequests.current == nil
    }

    /// Whether scrolling puts the bar away here: on a phone held upright.
    private var scrollingHidesBar: Bool {
        isCompact && showsCompactToolbar && isUpright && MobileBrowserRootContent.isPhone
            && BrowserDeviceAppearanceStore.shared.hidesBarWhileScrolling
    }

    /// Whether nothing needs the bar over `page`, so scrolling may take it.
    private func barMayHide(over page: MobileBrowserPage?) -> Bool {
        guard let page, !voiceOverIsOn, !switchControlIsOn else { return false }
        let pageNeedsBar =
            page.isFindPresented || page.elementPicker.isActive || page.readerModeState.isActive
            || page.sitePermissionRequests.current != nil
        let windowNeedsBar =
            isAddressEditing || isCompactPaletteShown || siteControlsShow || transientPageCoversPage || isEditingBar
        return !pageNeedsBar && !windowNeedsBar
    }

    /// The whole bar at its edge.
    private func wholeBar(_ bar: MobileBarContext?, pageActions: MobileSelectedPageActionPort?) -> some View {
        compactPageToolbar(bar, pageActions: pageActions)
            .environment(\.colorScheme, barColorScheme)
            // Beside the side toolbar the bar stands in the row of its last
            // button however tall it is. Over the keyboard there is no such
            // row, and no room below the bar.
            .frame(
                minHeight: controlPlacement.pageBarDescent > 0 && barEdge == .bottom
                    ? MobileBrowserPageViewport.compactToolbarHeight : nil
            )
            .offset(y: keyboardIsShown ? 0 : barDescent)
            // The page has the keyboard, so the bar slides down out
            // of its way and comes back up once the keyboard goes.
            .offset(y: keyboardHidesToolbar ? MobileBrowserPageViewport.compactToolbarHeight : 0)
            .opacity(keyboardHidesToolbar ? 0 : 1)
            .allowsHitTesting(!keyboardHidesToolbar)
            .accessibilityHidden(keyboardHidesToolbar)
            .padding(bottomBarOutsets)
            .padding(.top, barEdge == .top ? controlPlacement.topBarExtraPadding : 0)
            .zIndex(1)
    }

    /// The scheme of the bar's ink. Over a Start Page the bar stands on the
    /// Space's colors.
    private var barColorScheme: ColorScheme {
        isOnStartPage ? startPageHeaderColorScheme ?? colorScheme : colorScheme
    }

    /// The bar as a column beside the page of a phone on its side.
    private func sideColumn(_ bar: MobileBarContext, beside side: MobileSideWindow) -> some View {
        MobileSideColumn(
            side: side,
            context: bar,
            isOnStartPage: isOnStartPage,
            address: address,
            openPalette: openLocation ?? {},
            stepTab: { direction in
                guard swipeShownTab != nil else { return }
                tabSwipe.step(
                    direction, reduceMotion: reduceMotion, neighbors: { browser.swipeNeighbors }, land: showSwipedTab)
            }
        )
        .environment(\.colorScheme, barColorScheme)
    }

    /// The Start Page's way back to the tabs.
    private var startPageBar: some View {
        MobileCompactStartPageToolbar(showTabViewer: showTabViewer)
            .environment(\.colorScheme, startPageHeaderColorScheme ?? colorScheme)
            .safeAreaPadding(.bottom, 0)
            // The Start Page's field has the keyboard and its
            // rows run down to it, so the button slides down
            // out of their way as the page's bar does.
            .offset(
                y: keyboardHidesStartPageToolbar ? MobileBrowserPageViewport.compactToolbarHeight : 0
            )
            .opacity(keyboardHidesStartPageToolbar ? 0 : 1)
            .allowsHitTesting(!keyboardHidesStartPageToolbar)
            .accessibilityHidden(keyboardHidesStartPageToolbar)
            .padding(bottomBarOutsets)
            .zIndex(1)
    }

    /// The compact page's address bar, with the bar's buttons around it.
    private func compactPageToolbar(
        _ bar: MobileBarContext?, pageActions: MobileSelectedPageActionPort?
    ) -> some View {
        MobileCompactPageToolbar(
            browser: browser,
            pageActions: pageActions,
            context: bar,
            isShrunk: barIsAway,
            windowButtonsEdge: barEdge == .top ? windowButtonsEdge : nil,
            address: $address,
            isAddressEditing: $isAddressEditing,
            submitAddress: submitAddress,
            beginNewTab: beginNewTab,
            showToolbar: showCompactToolbar,
            tabSwipe: tabSwipe,
            canSwipeTabs: swipeShownTab != nil,
            swipeNeighbors: { browser.swipeNeighbors },
            showSwipedTab: showSwipedTab,
            transition: .revealTabViewer(from: barEdge),
            compactTransitionEnded: compactTransitionEnded,
            openPalette: paletteMode == nil ? nil : openLocation,
            isPaletteShown: isCompactPaletteShown,
            commandSurfaceNamespace: compactPaletteNamespace,
            commandPaletteHandoff: compactPaletteHandoff
        )
        .safeAreaPadding(.bottom, 0)
    }

    // MARK: - Actions - Bar's room

    /// How far below its usual place a bar at the page's bottom rests: in one
    /// row with a side toolbar's last button, or near the display's edge once
    /// it has shrunk.
    private var barDescent: CGFloat {
        guard barEdge == .bottom else { return 0 }
        guard controlPlacement.pageBarDescent == 0 else { return controlPlacement.pageBarDescent }
        guard barIsAway else { return 0 }
        let restingDistance = resolvedSafeAreaInsets.bottom + MobileBrowserChromeLayout.compactToolbarVerticalPadding
        return max(0, restingDistance - MobileBrowserChromeLayout.capsuleEdgeDistance)
    }

    private var isOnStartPage: Bool { browser.shownTab.map { $0.surface == .startPage } ?? true }

    /// The room the bar has at its edge, all of it while only scrolling has put
    /// the bar away.
    private var barHeight: CGFloat {
        compactToolbarIsHidden && barIsAway
            ? MobileBrowserPageViewport.compactDomainChipHeight : MobileBrowserPageViewport.compactToolbarHeight
    }

    /// The room a bar at the page's top takes, or none while it stands at the
    /// bottom.
    private var topBarRoom: CGFloat {
        guard standingBarEdge == .top else { return 0 }
        return barHeight + controlPlacement.topBarExtraPadding
    }

    /// How much of the page a bar at its top covers: none while the passwords
    /// band pushes the page down from under the bar.
    private var coveredTopRoom: CGFloat { credentialBandShows ? 0 : topBarRoom }

    /// The room a bar at the page's bottom takes, or none while it stands
    /// anywhere else or the keyboard has its place.
    private var bottomBarRoom: CGFloat {
        guard standingBarEdge == .bottom, !keyboardHidesToolbar else { return 0 }
        return barHeight
    }

    /// The room under a bar that stands along a compact page's foot.
    private var compactPageBarBottomPadding: CGFloat {
        standingBarEdge == .bottom
            ? bottomBarRoom + MobileBrowserChromeLayout.compactFindToolbarGap
            : MobileBrowserChromeLayout.findFallbackBottomPadding
    }

    /// The room a Peek or a Quick Window leaves for the bar under it.
    private var cardRoomAboveBar: CGFloat {
        standingBarEdge == .bottom ? compactPageBarBottomPadding : 0
    }

    /// The room a Peek or a Quick Window leaves for the bar over it.
    private var cardRoomBelowBar: CGFloat {
        topBarRoom > 0 ? topBarRoom + MobileBrowserChromeLayout.compactFindToolbarGap : 0
    }

    // MARK: - Actions - Palette beside the column

    /// The width the palette lies in, the margin it keeps at its sides
    /// included.
    private var sidePaletteRoom: CGFloat {
        MobileSideLayout.paletteMaximumWidth + 2 * BrowserCommandPaletteMetrics.fieldRegionMargin
    }

    /// Where the palette's input line stands with no address to grow out of:
    /// at the top, which leaves its results what room the keyboard does.
    private func sidePaletteField(across size: CGSize) -> CGRect {
        CGRect(
            x: 0, y: MobileSideLayout.paletteInset, width: size.width,
            height: MobileCompactAddressBarLayout.minimumHeight)
    }

    // MARK: - Actions - Keyboard

    /// Whether the software keyboard covers the window's bottom, judged
    /// against the window as it is now: a report can come before a turn ends.
    private var keyboardIsShown: Bool { keyboard.coversBottom(ofWindowOf: windowSize) }

    /// Whether the page's bar is out of the way of the keyboard. Typing into
    /// the page, such as filling in a form, needs the room more than the bar
    /// does; the bar stays while its own field, the palette or the find bar
    /// has the keyboard, and on the Start Page, whose field is the bar.
    private var keyboardHidesToolbar: Bool {
        guard isCompact, side == nil, barEdge == .bottom, keyboardIsShown, !isAddressEditing, !isCompactPaletteShown
        else { return false }
        guard let page = pages.activePage, !page.isFindPresented, !page.elementPicker.isActive else { return false }
        return browser.shownTab.map { $0.surface != .startPage } ?? false
    }

    /// Whether the Start Page's Tabs button is out of the way of the keyboard.
    /// On the Start Page the keyboard belongs to the page's own field, whose
    /// rows run down to it.
    private var keyboardHidesStartPageToolbar: Bool {
        guard isCompact, keyboardIsShown else { return false }
        return browser.shownTab.map { $0.surface == .startPage } ?? true
    }

    private var selectedSpaceIsLocked: Bool {
        browser.shownSpace.map(spaceAccess.isLocked) ?? false
    }

    private func restoreSelectedTab() {
        // The floating detail remains mounted behind the sidebar's lock view.
        // Relocking deactivates its page; that must never trigger auto-restore.
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space) else { return }
        // The launch shows a web page once the content rules are ready, so it
        // loads once.
        guard browser.shownTab?.nativeContent != nil || !pages.contentBlocking.isAwaitingFirstLists else { return }
        pages.select()
    }

    /// Whether the palette rising from the compact bar shows: one was asked
    /// for, over a tab it can act on, as its layer requires.
    private var isCompactPaletteShown: Bool {
        guard paletteMode?.wrappedValue != nil, let source = browser.shownTabAssignment else { return false }
        return isPaletteSourceAvailable(source)
    }

    /// Which of the compact address bar and the palette holds their shared
    /// identity: the palette's surface grows out of the bar's and shrinks back
    /// into it.
    private var compactPaletteHandoff: BrowserCommandPaletteHandoff {
        .resolve(
            isPaletteShown: isCompactPaletteShown,
            isFieldOnScreen: standingBarEdge != nil && !barIsAway,
            animates: BrowserCommandSurfaceMorph.animatesCommandPalette(reduceMotion: reduceMotion)
        )
    }

    private var emptySelectionPaletteActions: BrowserEmptySelectionPaletteActions? {
        guard let space = browser.shownSpace, browser.shownTab == nil else { return nil }
        return BrowserEmptySelectionPaletteActions(
            source: BrowserSpaceRuntimeAssignment(space: space),
            browser: browser,
            accessController: spaceAccess,
            didSelectTab: {
                pages.select()
                address = browser.shownTab?.url ?? ""
            }
        )
    }

    /// Puts away the keyboard the Start Page's field holds.
    private func endStartPageEditing() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    private func isPaletteSourceAvailable(
        _ source: BrowserTabRuntimeAssignment
    ) -> Bool {
        browser.isPaletteSourceAvailable(source, accessController: spaceAccess)
    }
}

/// The page area without the strip a toolbar beside the page has to itself. It
/// runs on past the top and bottom, where a page lies under the bars.
private struct MobilePageBesideToolbar: Shape {
    // MARK: - Static Variables

    private static let verticalReach: CGFloat = 1_000

    // MARK: - Variables

    var strip: EdgeInsets

    var animatableData: EdgeInsets.AnimatableData {
        get { strip.animatableData }
        set { strip.animatableData = newValue }
    }

    // MARK: - Actions - Drawing

    func path(in rect: CGRect) -> Path {
        Path(
            CGRect(
                x: rect.minX + strip.leading, y: rect.minY - Self.verticalReach,
                width: max(0, rect.width - strip.leading - strip.trailing),
                height: rect.height + 2 * Self.verticalReach))
    }
}

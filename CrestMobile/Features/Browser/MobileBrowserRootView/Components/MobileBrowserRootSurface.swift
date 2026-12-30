import SwiftUI

struct MobileBrowserRootSurface<Compact: View, Regular: View, Palette: View>:
    View, BrowserChromeAnimating
{
    let presentation: MobileBrowserPresentation
    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let navigation: MobileBrowserNavigationState
    let transientBrowsing: BrowserTransientBrowsingCoordinator
    let spaceAccess: BrowserSpaceAccessController
    let preferredSidebarWidth: CGFloat
    let windowLayout: MobileWindowLayoutModel
    let windowGeometry: MobileWindowGeometry
    let isCommandPalettePresented: Bool
    /// Whether the window shows its notices, which a sheet over it shows
    /// instead.
    let showsNotices: Bool
    let reduceMotion: Bool
    let didPromoteTransientPage: () -> Void
    let compact: Compact
    let regular: (MobileRegularWindowLayout) -> Regular
    let palette: (EdgeInsets) -> Palette
    @Environment(\.layoutDirection) private var layoutDirection
    /// Whether something plays, which a window's layout keeps room for.
    @State private var playsMedia = false
    /// The fold as the window's whole height has it. A page's form bar over the
    /// keyboard reaches up into the fold, and what is left over it is no longer
    /// divided by one.
    @State private var wholeWindowFold: MobileBrowserFold?

    private var sidebarOnRight: Bool { BrowserDeviceAppearanceStore.shared.sidebarOnRight }
    /// Whether a fold gives the open tabs a half as cards, or the display is
    /// taken as flat but for the pages of a split.
    private var foldTakesCards: Bool { BrowserDeviceAppearanceStore.shared.cardsTakeFoldedHalf }

    var body: some View {
        ZStack {
            if !presentation.presentsPageOverTabViewer {
                SpaceBackdropBlend(
                    spaces: browser.availableSpaces,
                    selectedSpace: browser.shownSpace
                ) {
                    BrowserWindowAtmosphere(space: $0)
                }
                .ignoresSafeArea()
            }

            if presentation.presentsPageOverTabViewer {
                compact
            } else {
                GeometryReader { proxy in
                    let divided = MobileBrowserFold.dividing(proxy) ?? wholeWindowFold
                    // A window being arranged lies as it does flat, since that
                    // is the layout a person arranges.
                    let fold = windowLayout.editing.isActive ? nil : divided
                    let layout = regularLayout(in: proxy, across: fold)
                    // The palette keeps clear of the window's own buttons, which
                    // the page runs up under.
                    let buttonsInsets = UIEdgeInsets(
                        top: layout.pageButtonsRoom(at: navigation.visibleRegularSidebarPresentation), left: 0,
                        bottom: 0, right: 0)
                    regular(layout)
                        .environment(\.mobileBrowserFold, fold)
                        .environment(\.mobileCardsHalf, layout.cardsHalf)
                        .environment(\.mobileFoldShowsCards, fold != nil && foldTakesCards)
                        // Folding the device halfway puts its editor away.
                        .onChange(of: divided != nil) { _, isFolded in
                            if isFolded { windowLayout.editing.end() }
                        }
                        .allowsHitTesting(!isCommandPalettePresented)
                        .modifier(MobileCoveredContent(isCovered: isCommandPalettePresented))
                        .overlayPreferenceValue(BrowserRootPageBoundsKey.self) { anchor in
                            GeometryReader { pageProxy in
                                let rect = anchor.map { pageProxy[$0] } ?? CGRect(origin: .zero, size: pageProxy.size)
                                palette(
                                    BrowserChromeAppearance.contentInsets(
                                        for: rect.inset(by: buttonsInsets), in: pageProxy.size,
                                        direction: layoutDirection))
                            }
                        }
                }
                .background { foldProbe }
            }
        }
        .background {
            if !presentation.presentsPageOverTabViewer, windowLayout.isArranged {
                MobileLayoutMediaReader(isPrivateBrowsing: browser.isPrivateBrowsing, playsMedia: $playsMedia)
            }
        }
        .overlay {
            if presentation.presentsPageOverTabViewer && !navigation.compactShowsPage {
                MobileTransientBrowsingOverlay(
                    browser: browser,
                    pages: pages,
                    coordinator: transientBrowsing,
                    spaceAccess: spaceAccess,
                    didPromote: didPromoteTransientPage,
                    showsPeeks: false
                )
            }
        }
        .overlay(alignment: .top) {
            if showsNotices, !presentation.presentsPageOverTabViewer || !navigation.compactShowsPage {
                BrowserNoticeLayer(
                    notices: pages.notices,
                    alignment: presentation.presentsPageOverTabViewer ? .top : .topTrailing,
                    topInset: presentation.overlayTopPadding,
                    sideInset: MobileBrowserRootLayout.displayEdgeMargin
                )
            }
        }
        // What the core refused for a selection of tabs is information, not a
        // decision: it shows in the window's notice capsule, as on the Mac,
        // and asks nothing of the person.
        .onChange(of: browser.tabMultiSelection.message) { _, message in
            guard let message else { return }
            browser.tabMultiSelection.message = nil
            BrowserNoticeCenter.shared.post(
                BrowserNotice(message: message, systemImage: "exclamationmark.triangle"), for: browser.windowID)
        }
        .onChange(of: transientBrowsing.orphanedPeeks(in: browser), initial: true) {
            transientBrowsing.reconcilePeeks(in: browser)
        }
        .onChange(of: transientBrowsing.peekRequests, initial: true) {
            pages.retainPeekPages(for: transientBrowsing.peekRequests)
        }
        .transaction { transaction in
            if reduceMotion {
                transaction.disablesAnimations = true
            }
        }
        .animation(
            BrowserCommandSurfaceMorph.commandPaletteAnimation(reduceMotion: reduceMotion),
            value: isCommandPalettePresented
        )
    }

    /// Reads the fold from the window's whole height, which the keyboard and
    /// what stands over it never shorten.
    private var foldProbe: some View {
        Color.clear
            .onGeometryChange(for: MobileBrowserFold?.self) {
                MobileBrowserFold.dividing($0)
            } action: {
                wholeWindowFold = $0
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .accessibilityHidden(true)
    }

    // MARK: - Actions - Layout

    /// How a wide window as large as `proxy` stands its sidebar and its page:
    /// as its own layout has them, or as Crest does while nobody has changed
    /// it. A fold that gives the open tabs a half as cards goes before both.
    private func regularLayout(in proxy: GeometryProxy, across fold: MobileBrowserFold?) -> MobileRegularWindowLayout {
        let frame = proxy.frame(in: .global)
        let presentsColumns = browser.shownCards.count > 1
        let cardsHalf =
            foldTakesCards ? MobileCardsHalf.given(by: fold, presentsColumns: presentsColumns) : nil
        func layout(onRight: Bool, placement: TouchWindowPlacement? = nil) -> MobileRegularWindowLayout {
            MobileRegularWindowLayout(
                availableWidth: proxy.size.width,
                preferredSidebarWidth: preferredSidebarWidth,
                foldSpan: fold?.columnSpan(across: frame, direction: layoutDirection),
                sidebarEdge: BrowserChromeAppearance.sidebarEdge(onRight: onRight, in: layoutDirection),
                presentsColumns: presentsColumns,
                // The keyboard shortens the window but never turns the display
                // on its side.
                sharesTopBandWithStatusBar: MobileBrowserFold.isFoldable(proxy)
                    && proxy.size.height + proxy.safeAreaInsets.bottom > proxy.size.width,
                placement: placement,
                buttonsRoom: windowGeometry.buttonsRoom(
                    sidebarOnRight: onRight, placement: placement, in: layoutDirection),
                foldRows: fold?.rowSpan(down: frame),
                availableHeight: proxy.size.height,
                offeredCardsHalf: cardsHalf,
                cardsAreAway: navigation.cardsAreAway,
                floatsCardsOverHalf: foldTakesCards
            )
        }
        let own = layout(onRight: sidebarOnRight)
        guard windowLayout.isArranged,
            let placement = windowLayout.placement(
                facts(across: proxy.size.width, beside: own), cardsHalf: own.offeredCardsHalf)
        else { return own }
        return layout(onRight: placement.sidebar.map { $0.edge == .trailing } ?? sidebarOnRight, placement: placement)
    }

    /// What the core needs to know of the window to say where its layout
    /// stands. Editing keeps room for what plays, so its piece can be moved
    /// while nothing does.
    private func facts(across width: CGFloat, beside own: MobileRegularWindowLayout) -> TouchWindowFacts {
        TouchWindowFacts(
            width: Double(width), sidebarWidth: Double(own.sidebarWidth),
            sidebarShown: own.docksSidebar(at: navigation.visibleRegularSidebarPresentation),
            primary: sidebarOnRight ? .trailing : .leading,
            hasSystemColumn: MobileFoldingDevice.shared.hasSystemColumn,
            windowButtons: windowGeometry.windowButtonsEdge == nil ? nil : TouchWindowPlacement.windowButtons,
            buttonsEdge: windowGeometry.windowButtonsAreOnRight(in: layoutDirection) ? .trailing : .leading,
            playsMedia: playsMedia || windowLayout.editing.isActive,
            pinnedTabs: browser.shownSpace?.shownPins.count ?? 0, spaces: browser.availableSpaces.count,
            isArranging: windowLayout.editing.isActive)
    }
}

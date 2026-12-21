import SwiftUI

struct BrowserRootShell: View, BrowserChromeAnimating {
    // MARK: - Variables

    let model: BrowserRootModel
    let transientBrowsing: BrowserTransientBrowsingCoordinator
    let spaceSettingsPresentation: BrowserSpaceSettingsPresentationState
    let shortcuts: BrowserShortcutStore?
    @Binding var storedSidebarWidth: Double
    let commandSurfaceNamespace: Namespace.ID
    let tabPromotionNamespace: Namespace.ID

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.browserRootStylesWindow) private var stylesWindow
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var downloadFeedback = BrowserMacDownloadFeedbackState()
    @State private var windowControlsAnchor = BrowserWindowControlsAnchor()
    private var revealsSidebarInFullscreen: Bool { BrowserDeviceAppearanceStore.shared.revealsSidebarInFullScreen }

    /// The shell places the sidebar; the page frames under it read the rest.
    private var sidebarOnRight: Bool { BrowserDeviceAppearanceStore.shared.sidebarOnRight }
    private var sidebarEdge: HorizontalEdge {
        BrowserChromeAppearance.sidebarEdge(onRight: sidebarOnRight, in: layoutDirection)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        ZStack(alignment: .leading) {
            BrowserRootFullscreenContent(
                pages: model.pages,
                revealsSidebar: revealsSidebarInFullscreen,
                sidebarEdge: sidebarEdge
            ) {
                standardContent
            } sidebar: {
                sidebarSurface
                    .modifier(BrowserCommandPaletteBackgroundGuard(chrome: model.chrome))
            } controls: {
                shellControls
                    .modifier(BrowserCommandPaletteBackgroundGuard(chrome: model.chrome))
            }
            .animation(chromeAnimation(CrestMotion.collection), value: sidebarOnRight)
            .animation(
                model.sidebarAnimation(
                    model.isSidebarApproachingDock
                        ? CrestMotion.sidebarDockAttachment
                        : CrestMotion.sidebarMorph,
                    reduceMotion: reduceMotion
                ),
                value: model.chrome.columnVisibility
            )
            .animation(
                model.sidebarAnimation(
                    model.isSidebarApproachingDock
                        ? CrestMotion.sidebarDockAttachment
                        : model.isSidebarMorphing
                            ? CrestMotion.sidebarMorph
                            : CrestMotion.floatingPane,
                    reduceMotion: reduceMotion
                ),
                value: model.isFloatingSidebarPresented
            )
            .animation(
                model.sidebarAnimation(CrestMotion.sidebarDockApproach, reduceMotion: reduceMotion),
                value: model.isSidebarApproachingDock
            )

            // Window focus gates the edge reveal in the shell and over a page
            // in full screen alike, so it is followed whichever shows.
            BrowserWindowFocusBridge(isWindowFocused: model.isWindowFocusedBinding)
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // The window's chrome belongs to the window, not to the chrome a
            // fullscreen page hides: taking it down would restore the window's
            // style while AppKit is carrying it into fullscreen.
            // With the address bar on top the buttons stay at the window's top
            // left in every sidebar state, over the window's address bar or the
            // leading card's when the sidebar does not hold them. Otherwise
            // the sidebar's card carries them wherever it goes, across the
            // window too when it changes sides.
            if stylesWindow {
                BrowserNativeWindowControlsHost(model: model, anchor: windowControlsAnchor)
            }

            // A held Most Recent Tab shortcut shows the recent tabs over the
            // window, fullscreen page or not.
            BrowserRecentTabsLayer(chrome: model.chrome)

            // The card of the tab the sidebar is rested on shows beside the
            // sidebar and over the page, a floating sidebar's too.
            BrowserMacTabPreviewLayer(model: model)
        }
        // Notices stand in the top trailing corner of the page, below the
        // bars along its top, and over a fullscreen page too, so one posted
        // there is never lost.
        .overlayPreferenceValue(BrowserRootPageBoundsKey.self) { anchor in
            BrowserRootNoticeOverlayHost(model: model, anchor: anchor)
        }
        .overlayPreferenceValue(BrowserRootPageBoundsKey.self) { anchor in
            GeometryReader { proxy in
                let rect = anchor.map { proxy[$0] } ?? CGRect(origin: .zero, size: proxy.size)
                BrowserRootCommandPaletteLayer(
                    model: model,
                    shortcuts: shortcuts,
                    spaceSettingsPresentation: spaceSettingsPresentation,
                    commandSurfaceNamespace: commandSurfaceNamespace,
                    contentInsets: BrowserChromeAppearance.contentInsets(
                        for: rect, in: proxy.size, direction: layoutDirection
                    ),
                    fieldOrigin: proxy.frame(in: .global).origin
                )
            }
        }
        // One per-window host answers for every row and tile in this shell,
        // so the sidebar reads it from here rather than being handed a value
        // per tab through the tree between them.
        .environment(downloadFeedback)
        .environment(model.extensionTileLift)
        .environment(\.spacePagerPresentation, model.chrome.spacePagerPresentation)
        .onChange(
            of: model.chrome.utilityPresentation.isSidebarInteractionActive
        ) { _, isActive in
            model.sidebarInteractionChanged(
                isActive,
                reduceMotion: reduceMotion
            )
        }
        .modifier(BrowserRootPermissionObserver(model: model, reduceMotion: reduceMotion))
        .transaction { transaction in
            if reduceMotion {
                transaction.disablesAnimations = true
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .modifier(BrowserRootFullscreenSidebarObserver(model: model, revealsInFullscreen: revealsSidebarInFullscreen))
        .onChange(of: model.chrome.spaceShortcutSidebarRequest) {
            model.revealSidebarForSpaceShortcut(reduceMotion: reduceMotion)
        }
        .onChange(of: transientBrowsing.orphanedPeeks(in: model.browser), initial: true) {
            transientBrowsing.reconcilePeeks(in: model.browser)
        }
        .onChange(of: transientBrowsing.peekRequests, initial: true) {
            model.pages.retainPeekPages(for: transientBrowsing.peekRequests)
        }
    }

    private var standardContent: some View {
        ZStack(alignment: .leading) {
            BrowserSpaceManagerBackdrop(state: model.spaceManager)

            BrowserRootBackdrop(
                space: model.browser.shownSpace,
                spaces: model.browser.availableSpaces
            )
            .modifier(BrowserSpaceManagerRecede(state: model.spaceManager))

            pageAndSidebar
                // The stage keeps the page and the sidebar out of the way
                // under the Space manager itself.
                .modifier(BrowserSpaceManagerRecede(state: model.spaceManager, guardsContent: false))

            // Over the whole window, the sidebar and the page with its bars.
            // Its stage keeps out of the way under the command palette
            // itself.
            BrowserSpaceManager(model: model)

            BrowserMacDownloadFeedbackLayer(model: model, feedback: downloadFeedback)
                .zIndex(BrowserRootMetrics.utilityFanZIndex + 1)

            BrowserRootDragPreviewLayer(
                model: model,
                reduceMotion: reduceMotion
            )
        }
    }

    /// The page and the sidebar on the window's stage, which moves them
    /// between places frame by frame outside SwiftUI, and the controls along
    /// the sidebar's edge.
    private var pageAndSidebar: some View {
        let placement = BrowserShellStagePlacement(
            presentation: model.sidebarPresentation, width: model.sidebarWidth, edge: sidebarEdge,
            isApproachingDock: model.isSidebarApproachingDock)
        return ZStack(alignment: .leading) {
            BrowserShellStagePageBounds(placement: placement)
            BrowserShellStage(
                placement: placement,
                motion: BrowserShellStageMotion(
                    slide: .chosen, reduceMotion: reduceMotion,
                    approachingDock: model.isSidebarApproachingDock, morphing: model.isSidebarMorphing),
                windowControls: windowControlsAnchor,
                isInert: { [model] in model.chrome.isCommandPalettePresented || model.spaceManager.isPresented },
                pageBarHeight: model.showsWindowTopBar ? BrowserPageBarMetrics.topSectionHeight : 0
            ) {
                BrowserSpacePageSurface(
                    model: model, transientBrowsing: transientBrowsing,
                    tabPromotionNamespace: tabPromotionNamespace, shortcuts: shortcuts
                )
                .clipped()
            } sidebar: {
                sidebarSurface
            } pageBar: { page in
                // Over the page and the sidebar alike, so the field it shares
                // with the sidebar is never hidden under either while it
                // moves between them.
                BrowserWindowAddressBarLayer(
                    model: model, transientBrowsing: transientBrowsing, page: page,
                    commandSurfaceNamespace: commandSurfaceNamespace)
            }
            shellControls
                .frame(maxWidth: .infinity, alignment: sidebarEdge == .leading ? .leading : .trailing)
                .transaction { $0.animation = nil }
                .modifier(BrowserCommandPaletteBackgroundGuard(chrome: model.chrome))
                .modifier(BrowserSpaceManagerRecede(state: model.spaceManager))
        }
    }

    private var sidebarSurface: some View {
        BrowserRootSidebarSurfaceLayer(
            presentation: model.sidebarPresentation,
            width: model.sidebarWidth,
            edge: sidebarEdge,
            space: model.browser.shownSpace,
            reduceTransparency: reduceTransparency,
            spaces: model.browser.availableSpaces,
            isRevealedByPointer: model.isFloatingSidebarRevealedByPointer,
            isResizing: model.sidebarWidthTransaction.isResizing,
            isMorphing: model.isSidebarMorphing,
            hoverChanged: {
                model.sidebarSurfaceHoverChanged(
                    $0,
                    reduceMotion: reduceMotion
                )
            }
        ) {
            BrowserRootSidebarContent(
                model: model,
                commandSurfaceNamespace: commandSurfaceNamespace,
                tabPromotionNamespace: tabPromotionNamespace
            )
            // The window's buttons ride on the card along its top edge.
            .overlay(alignment: .top) {
                BrowserWindowControlsAnchorMarker(anchor: windowControlsAnchor)
                    .frame(maxWidth: .infinity)
                    .frame(height: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .background {
            BrowserSidebarPointerNavigationHost(model: model)
        }
        // A floating sidebar keeps Split View from handing the pointer to
        // the card beneath it.
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            model.splitCoveringChrome.sidebarFrame = $0
        }
    }

    private var shellControls: some View {
        BrowserRootShellControls(
            model: model, storedSidebarWidth: $storedSidebarWidth, sidebarEdge: sidebarEdge)
    }
}

/// Tab selection is observed here so the ordinary shell's inputs stay stable
/// when only the page occupying it changes.
///
/// A page alone in full screen keeps the sidebar's hover area when the person
/// asked for it, and the sidebar floats over the page without moving it.
private struct BrowserRootFullscreenContent<Content: View, Sidebar: View, Controls: View>: View {
    let pages: BrowserPagePool
    let revealsSidebar: Bool
    let sidebarEdge: HorizontalEdge
    @ViewBuilder let content: Content
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let controls: Controls

    var body: some View {
        if let page = pages.activePage, page.isContentFullscreen {
            ZStack(alignment: .leading) {
                BrowserPlatformWebView(
                    page: page,
                    isPageActive: true,
                    focusRestorationGate: .suppressed
                )
                .environment(\.browserPagePresentationWindowID, pages.windowID)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)

                if revealsSidebar {
                    sidebar.frame(maxWidth: .infinity, alignment: edgeAlignment)
                    controls.frame(maxWidth: .infinity, alignment: edgeAlignment)
                }
            }
            .ignoresSafeArea()
        } else {
            content
        }
    }

    private var edgeAlignment: Alignment {
        sidebarEdge == .leading ? .leading : .trailing
    }
}

private struct BrowserRootPermissionObserver: ViewModifier {
    // MARK: - Types

    /// The active page's waiting request, and whether the sidebar's field is
    /// where it asks.
    private struct Prompt: Equatable {
        let requestID: UUID?
        let asksInSidebar: Bool
    }

    // MARK: - Variables

    let model: BrowserRootModel
    let reduceMotion: Bool

    /// A page card's bar asks on its own card, as a split's cards always do,
    /// so the sidebar comes out only while its field is where the request
    /// asks: when a request arrives there, or when a request still waiting
    /// moves there, as the address bar returns to the sidebar or a split ends.
    func body(content: Content) -> some View {
        content.onChange(of: prompt) { _, prompt in
            if prompt.requestID != nil, prompt.asksInSidebar {
                model.presentFloatingSidebar(reduceMotion: reduceMotion)
            }
        }
    }

    private var prompt: Prompt {
        Prompt(
            requestID: model.pages.activePage?.sitePermissionRequests.current?.id,
            asksInSidebar: !model.showsPageCardBars && !model.presentsSplitBars)
    }
}

/// Reads `isCommandPalettePresented` in a leaf view so toggling the command
/// palette never invalidates `BrowserRootShell.body`.
private struct BrowserSidebarPointerNavigationHost: View {
    let model: BrowserRootModel

    var body: some View {
        BrowserSidebarPointerNavigation(
            isSidebarVisible:
                model.sidebarPresentation.showsSidebar
                && !model.chrome.isCommandPalettePresented,
            perform: model.handleAuxiliaryMouseAction,
            navigationTargets: { [pages = model.pages] in pages.livePages },
            activeTarget: { [pages = model.pages] in pages.activePage }
        )
    }
}

/// Reads `showsPageCardBars` in a leaf view so swapping address bar placement
/// never invalidates `BrowserRootShell.body`. The Space manager's bar holds
/// the window's buttons at its leading end while it stands over the window.
/// Over a split they share the line of its cards' bars.
private struct BrowserNativeWindowControlsHost: View {
    let model: BrowserRootModel
    let anchor: BrowserWindowControlsAnchor

    var body: some View {
        let managesSpaces = model.spaceManager.isPresented
        let presentation = model.sidebarPresentation
        // The sidebar carries the buttons while it holds the window's strip.
        // With the address bar on top they keep AppKit's place, or a split's
        // bars' line, which a sidebar beside them lifts them off as it docks.
        // Over the Space manager they keep AppKit's place.
        let isCarried = !model.showsPageCardBars && !managesSpaces
        BrowserNativeWindowControlsBridge(
            isVisible: presentation.showsWindowControls || !isCarried,
            anchor: anchor,
            carriesControls: isCarried,
            centerY: managesSpaces ? nil : model.windowControlsCenterOverCards
        )
        .frame(maxWidth: .infinity)
        .frame(height: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Computes notice padding in a leaf view so address-bar placement changes do
/// not rebuild `BrowserRootShell.body`.
private struct BrowserRootNoticeOverlayHost: View {
    let model: BrowserRootModel
    let anchor: Anchor<CGRect>?
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { proxy in
            BrowserNoticeLayer(notices: model.chrome.notices)
                .padding(noticeArea(page: anchor.map { proxy[$0] }, in: proxy.size))
        }
    }

    private func noticeArea(page: CGRect?, in size: CGSize) -> EdgeInsets {
        guard let page, model.pages.activePage?.isContentFullscreen != true else { return EdgeInsets() }
        var insets = BrowserChromeAppearance.contentInsets(for: page, in: size, direction: layoutDirection)
        if model.showsPageCardBars || model.presentsSplitBars {
            insets.top += BrowserPageBarMetrics.topSectionHeight
        }
        return insets
    }
}

/// Observes `activePage?.isContentFullscreen` in a leaf modifier so switching
/// pages or toggling fullscreen never invalidates `BrowserRootShell.body`.
private struct BrowserRootFullscreenSidebarObserver: ViewModifier {
    let model: BrowserRootModel
    let revealsInFullscreen: Bool

    private var revealsOverFullscreenPage: Bool {
        revealsInFullscreen && model.pages.activePage?.isContentFullscreen == true
    }

    func body(content: Content) -> some View {
        content.onChange(of: revealsOverFullscreenPage, initial: true) { _, reveals in
            model.fullscreenSidebarRevealChanged(reveals)
        }
    }
}

/// Observes `isCommandPalettePresented` in a leaf modifier so toggling the
/// command palette never invalidates `BrowserRootShell.body`.
private struct BrowserCommandPaletteBackgroundGuard: ViewModifier {
    let chrome: BrowserChromeState

    func body(content: Content) -> some View {
        let isPresented = chrome.isCommandPalettePresented
        content
            .allowsHitTesting(!isPresented)
            .accessibilityHidden(isPresented)
    }
}

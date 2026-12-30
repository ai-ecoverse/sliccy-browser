import SwiftUI

/// The regular-width mobile shell uses the same sidebar surface and reservation
/// components as macOS. Mobile owns only the touch reveal control, the button a
/// hidden sidebar leaves, the pointer's reveal in `MobileSidebarPointerReveal`,
/// and the narrow-window decision that a docked sidebar cannot consume an
/// unusable page.
struct MobileRegularBrowserLayout<Sidebar: View, Detail: View>: View,
    BrowserChromeAnimating
{
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement

    private var appearance: BrowserDeviceAppearanceStore { .shared }
    /// The edge the window's own layout keeps the sidebar to, or the one the
    /// person chose for every sidebar.
    private var sidebarEdge: HorizontalEdge {
        guard layout.placement == nil else { return layout.sidebarEdge }
        return BrowserChromeAppearance.sidebarEdge(onRight: appearance.sidebarOnRight, in: layoutDirection)
    }

    let layout: MobileRegularWindowLayout
    let sidebarPresentation: BrowserSidebarPresentation
    @Binding var preferredSidebarWidth: CGFloat
    let reduceTransparency: Bool
    let layoutDirection: LayoutDirection
    let space: SpaceModel?
    var spaces: [SpaceModel] = []
    /// Floats a hidden sidebar over the page for a swipe at its edge.
    let showSidebar: () -> Void
    /// What the button a hidden sidebar leaves does, or nil for no button.
    let restoreSidebar: (() -> Void)?
    let commitSidebarWidth: (CGFloat) -> Void
    /// Whether the keyboard types into a field down in the sidebar, which has
    /// to stay in view over it.
    var sidebarTakesTyping = false
    /// Whether the keyboard covers the foot of the page, which keeps its
    /// height under it.
    var pageStaysForKeyboard = false
    let sidebar: Sidebar
    let detail: Detail

    /// How far the safe area holds the layout off the window's edges, which a
    /// hidden sidebar crosses too, so none of it stays beside the camera.
    @State private var safeAreaInsets = EdgeInsets()

    var body: some View {
        BrowserSidebarPageLayout(
            presentation: effectivePresentation, width: layout.reservedSidebarWidth, edge: sidebarEdge,
            detailInsets: EdgeInsets(top: 0, leading: 0, bottom: layout.pageBottomInset, trailing: 0)
        ) {
            detail
                .environment(\.mobilePageButtonsRoom, layout.pageButtonsRoom(at: sidebarPresentation))
                // The page and its color take their new place at once, rather
                // than the color sliding there after what the page shows.
                .transaction(value: layout.pageButtonsRoom(at: sidebarPresentation)) { $0.animation = nil }
                // Extend only the page; sidebar controls keep their safe-area placement.
                .ignoresSafeArea(pageBottomRegions, edges: .bottom)
                // It keeps its place and its size under tabs that come up over it.
                .opacity(typingHeight == nil ? 1 : 0)
                .animation(chromeAnimation(CrestMotion.sidebarMorph), value: typingHeight)
        } sidebar: {
            BrowserRootSidebarSurfaceLayer(
                presentation: effectivePresentation,
                width: layout.sidebarWidth,
                edge: sidebarEdge,
                space: space,
                reduceTransparency: reduceTransparency,
                spaces: spaces,
                hiddenClearance: sidebarEdge == .leading ? safeAreaInsets.leading : safeAreaInsets.trailing,
                hoverChanged: { _ in }
            ) {
                sidebar
            }
            // Where the status bar keeps to the far end of a band across the
            // top, the sidebar takes the rest of the band.
            .safeAreaPadding(.top, sidebarTopMargin)
            .ignoresSafeArea(.container, edges: runsSidebarToTopEdge ? .top : [])
            // Up over the page, it is as tall as the keyboard leaves the window.
            .frame(height: typingHeight, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .top)
            // The keyboard covers the sidebar's own buttons, as it does the
            // restore button, rather than lifting them over the open tabs. Under
            // a fold it leaves the sidebar no room at all, so what is typed into
            // there comes up over the page.
            .ignoresSafeArea(
                .keyboard, edges: sidebarTakesTyping && layout.cardsHalf?.standsBelowPage != true ? [] : .bottom
            )
            .padding(.top, typingHeight == nil ? layout.sidebarTopInset : 0)
            // Under a fold that runs across, the keyboard can leave the window
            // less room than the sidebar starts at. It hangs past that room
            // then, rather than taking the page down with it.
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
            .animation(chromeAnimation(CrestMotion.sidebarMorph), value: layout.cardsHalf)
            .animation(chromeAnimation(CrestMotion.sidebarMorph), value: typingHeight)
        } controls: {
            // An ornament keeps the sidebar's button in reach, so no part of
            // the page's edge has to answer for it.
            if effectivePresentation == .collapsed, layout.hasSidebar, !controlPlacement.standsInOrnament {
                BrowserCollapsedSidebarRevealControl(
                    capabilities: BrowserInteractionCapabilities(
                        supportsTouch: true
                    ),
                    showSidebar: showSidebar, edge: sidebarEdge
                )
                .zIndex(BrowserRootMetrics.floatingSidebarZIndex)
            } else if effectivePresentation == .docked, layout.resizesSidebar {
                BrowserSidebarResizeHandle(
                    width: $preferredSidebarWidth,
                    onResizeEnded: commitSidebarWidth, edge: sidebarEdge, floor: layout.leastSidebarWidth
                )
                // Towards the trailing edge, as SwiftUI mirrors an offset
                // itself.
                .offset(
                    x: (layout.sidebarWidth - MobileBrowserRootLayout.resizeHandleOverlap)
                        * (sidebarEdge == .leading ? 1 : -1)
                )
                .zIndex(BrowserRootMetrics.sidebarResizeControlZIndex)
            }
            Group {
                if leavesRestoreButton, let restoreSidebar {
                    MobileSidebarRestoreButton(edge: sidebarEdge, restoreSidebar: restoreSidebar)
                        .padding(.bottom, bottomBarClearance)
                }
            }
            .frame(
                maxWidth: .infinity, maxHeight: .infinity,
                alignment: sidebarEdge == .leading ? .bottomLeading : .bottomTrailing
            )
            // The keyboard covers the button rather than lifting it onto the
            // page's fields and the Start Page's results.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .zIndex(BrowserRootMetrics.floatingSidebarZIndex)
        }
        .onGeometryChange(for: EdgeInsets.self) {
            $0.safeAreaInsets
        } action: {
            safeAreaInsets = $0
        }
        .animation(chromeAnimation(CrestMotion.collection), value: sidebarEdge)
        .animation(
            chromeAnimation(
                effectivePresentation == .docked
                    ? CrestMotion.sidebarDockAttachment
                    : CrestMotion.sidebarMorph
            ),
            value: effectivePresentation
        )
        .animation(chromeAnimation(CrestMotion.sidebarMorph), value: leavesRestoreButton)
    }

    /// How tall the sidebar is while it stands over the page for what is typed
    /// into it, or nil while it keeps to its own place.
    private var typingHeight: CGFloat? { sidebarTakesTyping ? layout.typingHeight : nil }

    /// Whether a hidden sidebar leaves its button.
    private var leavesRestoreButton: Bool {
        effectivePresentation == .collapsed && layout.hasSidebar && restoreSidebar != nil && !keepsSidebarButton
    }

    /// How far that button stands up off the safe area, to clear a bar under
    /// the page, which keeps to the window's own bottom edge.
    private var bottomBarClearance: CGFloat {
        guard let bar = layout.placement?.bottom else { return 0 }
        let barHeight = CGFloat(bar.rows.count) * MobileLayoutBar.rowHeight + MobileLayoutBar.bottomInset
        return max(0, barHeight - safeAreaInsets.bottom)
    }

    /// Whether the sidebar's own button stays in sight without the sidebar:
    /// in an ornament, which always has it; in an arranged window wherever a
    /// person put it but in the sidebar; and in any other where the controls
    /// are toolbar items.
    private var keepsSidebarButton: Bool {
        guard !controlPlacement.standsInOrnament else { return true }
        guard let placement = layout.placement else { return controlPlacement.movesControlsToToolbar }
        return placement.keepsInView(.toggleSidebar)
            || [placement.column?.upper, placement.column?.lower].compactMap(\.self).joined()
                .contains { $0.command == .toggleSidebar }
    }

    /// What the page runs under at its foot. One rule takes both: apart, the
    /// display's margin comes back while the keyboard is up.
    private var pageBottomRegions: SafeAreaRegions {
        var regions: SafeAreaRegions = []
        if pageRunsToBottomEdge { regions.insert(.container) }
        if pageStaysForKeyboard { regions.insert(.keyboard) }
        return regions
    }

    /// Whether the page runs under the display's bottom edge, which a page over
    /// its cards ends well short of.
    private var pageRunsToBottomEdge: Bool {
        layout.pageBottomInset == 0
            && (appearance.isBorderless || controlPlacement.movesControlsToToolbar || layout.placement?.bottom != nil)
    }

    /// How far the sidebar stands from the display's top edge where nothing
    /// above holds it off. With its controls in the side toolbar its address
    /// field leads, out in the rounded corner, so it clears the corner;
    /// beside the status bar its controls lead, clear of the corner, and keep
    /// the layout margin. The first line of a layout's sidebar clears a
    /// visionOS window's corner alike.
    private var sidebarTopMargin: CGFloat {
        if controlPlacement.runsDownSide || controlPlacement.standsInOrnament && layout.placement != nil {
            return MobileBrowserRootLayout.displayCornerClearance
        }
        return runsSidebarToTopEdge ? MobileBrowserRootLayout.displayEdgeMargin : layout.buttonsRoom.overSidebar
    }

    /// Whether the sidebar takes the band beside the status bar: not where
    /// the controls ride in the top bar there.
    private var runsSidebarToTopEdge: Bool {
        layout.runsSidebarToTopEdge && !controlPlacement.carriesControlsInTopBar
    }

    /// Compact regular windows retain the desktop floating-card treatment, but
    /// do not reserve a sidebar width that would make the page unusable.
    private var effectivePresentation: BrowserSidebarPresentation {
        layout.presentation(of: sidebarPresentation)
    }
}

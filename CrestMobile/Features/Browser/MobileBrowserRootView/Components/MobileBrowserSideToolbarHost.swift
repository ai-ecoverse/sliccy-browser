import SwiftUI

/// Hosts a window's controls in the system toolbar where iOS lays bars out down
/// the side of the window: iPhone Duo, built with the iOS 27.1 SDK.
///
/// The content sits in a navigation stack whose bars carry the items the chrome
/// contributes through `.toolbar`. The system places them in the side column,
/// clear of the status bar and the camera. Held upright, the display keeps a
/// band across its top for the status bar and a top bar, and the items take
/// the top bar. Anywhere else the bars stay hidden, and the chrome draws its
/// own controls as it always has.
///
/// On the closed display a page can fill the window instead. Its controls then
/// stay in the chrome, and the side column carries the page's tools. While the
/// display stands like a laptop with its open tabs below the page, the bars hide
/// and the controls stand in a row over the tabs.
///
/// visionOS hangs a toolbar under every window, which takes the items from
/// anywhere in the window without a stack.
struct MobileBrowserSideToolbarHost: ViewModifier {
    /// The browser whose shown Space's tone the bar's glass follows. It is
    /// read here rather than by the view that applies this, so a change to the
    /// window never rebuilds that view in the middle of a change it is making.
    var browser: BrowserStore?
    /// What tells where a fold has the window's open tabs stand, read as late
    /// as the browser is and for the same reason.
    var navigation: MobileBrowserNavigationState?
    /// The scheme the bar's glass follows where no browser is given, or nil
    /// for the system's.
    var colorScheme: ColorScheme?
    /// How the page this hosts lays out where it fills the closed iPhone Duo,
    /// or nil for the controls' usual side toolbar.
    var closedDisplay: MobileBrowserControlPlacement?
    /// Whether that page hides the clock beside the camera.
    var hidesClock = false

    @Environment(\.mobileBrowserSideToolbarIsHosted) private var isHosted
    @Environment(\.colorScheme) private var contentColorScheme

    func body(content: Content) -> some View {
        if isHosted {
            // A stack already carries this window's bars; a second one would
            // take the items meant for it.
            content
        } else {
            #if canImport(SwiftUICore, _version: 8.0.85) && !os(visionOS)
                if #available(iOS 27.1, *) {
                    MobileBrowserSideToolbarStack(
                        core: browser?.core,
                        colorScheme: barColorScheme ?? contentColorScheme,
                        contentColorScheme: contentColorScheme,
                        closedDisplay: closedDisplay,
                        hidesClock: hidesClock,
                        navigation: navigation
                    ) {
                        content
                    }
                } else {
                    content
                }
            #elseif os(visionOS)
                content
                    .environment(\.mobileBrowserControlPlacement, .ornament)
                    .environment(\.mobileBrowserSideToolbarIsHosted, true)
            #else
                content
            #endif
        }
    }

    private var barColorScheme: ColorScheme? {
        browser?.shownSpace?.settings.paint.colorScheme(over: contentColorScheme) ?? colorScheme
    }
}

#if canImport(SwiftUICore, _version: 8.0.85) && !os(visionOS)
    /// The navigation stack whose bars carry the side toolbar, once the system
    /// has asked for one or the display keeps a top band for a top bar. A
    /// device that does neither keeps its content exactly as it was; one that
    /// has kept the stack from then on, so turning or folding it never rebuilds
    /// the window's content.
    @available(iOS 27.1, *)
    private struct MobileBrowserSideToolbarStack<Content: View>: View {
        /// The core that lays the window out, which hears that the display
        /// folds.
        let core: CrestCore?
        let colorScheme: ColorScheme
        let contentColorScheme: ColorScheme
        let closedDisplay: MobileBrowserControlPlacement?
        let hidesClock: Bool
        let navigation: MobileBrowserNavigationState?
        @ViewBuilder let content: Content

        @Environment(\.toolbarVerticalEdge) private var verticalEdge
        @State private var hostsBars = false
        /// Whether the window is on a foldable's inner display, which never
        /// lays its page out as the closed one does, or nil until it is
        /// measured.
        @State private var isOnInnerDisplay: Bool?
        /// Whether this is a foldable's inner display held upright, which keeps
        /// a band across its top for the status bar and a top bar. Its outer
        /// display and the inner one turned on its side lay bars down the side
        /// instead, which the vertical edge says first.
        @State private var sharesTopBandWithStatusBar = false

        var body: some View {
            Group {
                if hostsBars || verticalEdge != nil || sharesTopBandWithStatusBar {
                    // The bars draw in the stack's scheme and the content gets
                    // its own back, so only the bar's glass takes the tone.
                    NavigationStack {
                        MobileBrowserSideToolbarContent(
                            sharesTopBandWithStatusBar: sharesTopBandWithStatusBar,
                            closedDisplay: isOnInnerDisplay == true ? nil : closedDisplay,
                            navigation: navigation
                        ) {
                            content
                                .environment(\.colorScheme, contentColorScheme)
                        }
                    }
                    .environment(\.colorScheme, colorScheme)
                    // Only a folding phone's displays ask for these bars.
                    .environment(\.deviceFolds, true)
                    .environment(\.mobileBrowserIsOnClosedDisplay, verticalEdge != nil && isOnInnerDisplay == false)
                    // The clock hides only when it is asked from outside the
                    // stack.
                    .toolbarVisibility(clockVisibility, for: .statusBar)
                } else {
                    content
                }
            }
            .background { displayProbe }
            .onChange(of: verticalEdge != nil || sharesTopBandWithStatusBar, initial: true) { _, asksForBars in
                if asksForBars { hostsBars = true }
            }
            // The bars tell on either display, and the inner one's fold tells
            // on its own.
            .onChange(of: hostsBars || isOnInnerDisplay == true, initial: true) { _, folds in
                MobileFoldingDevice.shared.note(folds: folds, core: core)
            }
        }

        private var clockVisibility: Visibility {
            hidesClock && verticalEdge != nil && isOnInnerDisplay != true ? .hidden : .automatic
        }

        /// Reads whether the display folds and stands upright, from the window's
        /// whole height: the keyboard shortens the layout but never turns the
        /// display on its side. The display says it folds by the region it
        /// keeps for the fold. A hinge says nothing about the layout, and the
        /// system reports one, its state unknown, on devices that have none.
        private var displayProbe: some View {
            Color.clear
                .onGeometryChange(for: Bool.self) {
                    MobileBrowserFold.isFoldable($0)
                } action: {
                    isOnInnerDisplay = $0
                }
                .onGeometryChange(for: Bool.self) {
                    MobileBrowserFold.isFoldable($0) && $0.size.height > $0.size.width
                } action: {
                    sharesTopBandWithStatusBar = $0
                }
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .accessibilityHidden(true)
        }
    }

    /// The stack's root: it learns from the system which edge the bars prefer
    /// and tells the chrome below whether its controls are toolbar items.
    @available(iOS 27.1, *)
    private struct MobileBrowserSideToolbarContent<Content: View>: View {
        let sharesTopBandWithStatusBar: Bool
        let closedDisplay: MobileBrowserControlPlacement?
        let navigation: MobileBrowserNavigationState?
        @ViewBuilder let content: Content

        @Environment(\.toolbarVerticalEdge) private var verticalEdge

        var body: some View {
            let placement = MobileBrowserControlPlacement.fitting(
                verticalEdge: verticalEdge, sharesTopBandWithStatusBar: sharesTopBandWithStatusBar,
                closedDisplay: closedDisplay, cardsStandBelowPage: navigation?.cardsStandBelowPage == true)
            content
                .environment(\.mobileBrowserControlPlacement, placement)
                .environment(\.mobileBrowserSideToolbarIsHosted, true)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarVisibility(placement.barVisibility, for: .navigationBar, .bottomBar)
                // Items in the side column still give the navigation bar a
                // top inset of its own; the display's top is already clear.
                .ignoresSafeArea(.container, edges: placement.runsDownSide ? .top : [])
        }
    }
#endif

extension EnvironmentValues {
    /// Whether a side toolbar host already wraps this view. A presentation
    /// starts a window's controls over, so it sets this back to false.
    @Entry var mobileBrowserSideToolbarIsHosted = false

    /// Whether the window is on the outer display of a closed iPhone Duo.
    @Entry var mobileBrowserIsOnClosedDisplay = false
}

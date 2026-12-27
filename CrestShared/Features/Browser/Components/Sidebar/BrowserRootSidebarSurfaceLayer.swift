import SwiftUI

struct BrowserRootSidebarSurfaceLayer<Content: View>: View {
    // MARK: - Variables

    private let givenPresentation: BrowserSidebarPresentation
    let width: CGFloat
    let edge: HorizontalEdge
    let space: SpaceModel?
    let reduceTransparency: Bool
    let spaces: [SpaceModel]
    /// Whether the pointer brought a floating sidebar out by reaching the
    /// window edge.
    let isRevealedByPointer: Bool
    /// Whether the sidebar's edge is being dragged to resize it, which keeps
    /// a floating sidebar out until the drag lets go.
    let isResizing: Bool
    /// How tall the bar along the window's top stands where a floating
    /// sidebar would cover it, which the Mac's layout says, or nil for none.
    let topBarHeight: CGFloat?
    /// How far past its own width a hidden sidebar moves: what a safe area
    /// holds it off the window's edge by, as beside a phone's camera.
    let hiddenClearance: CGFloat
    let hoverChanged: @MainActor @Sendable (Bool) -> Void
    let content: Content

    @Environment(\.browserWindowCornerRadius) private var windowCornerRadius
    @Environment(\.browserSidebarStagedPresentation) private var stagedPresentation

    // MARK: - Initializers

    init(
        presentation: BrowserSidebarPresentation,
        width: CGFloat,
        edge: HorizontalEdge = .leading,
        space: SpaceModel?,
        reduceTransparency: Bool,
        spaces: [SpaceModel] = [],
        isRevealedByPointer: Bool = false,
        isResizing: Bool = false,
        topBarHeight: CGFloat? = nil,
        hiddenClearance: CGFloat = 0,
        hoverChanged: @escaping @MainActor @Sendable (Bool) -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.givenPresentation = presentation
        self.width = width
        self.edge = edge
        self.space = space
        self.reduceTransparency = reduceTransparency
        self.spaces = spaces
        self.isRevealedByPointer = isRevealedByPointer
        self.isResizing = isResizing
        self.topBarHeight = topBarHeight
        self.hiddenClearance = hiddenClearance
        self.hoverChanged = hoverChanged
        self.content = content()
    }

    // MARK: - Actions - Presentation

    /// The place the sidebar draws itself in: the shell's, or, where the
    /// window's stage carries the sidebar away and back, the place it last
    /// showed in.
    private var presentation: BrowserSidebarPresentation {
        stagedPresentation ?? givenPresentation
    }

    var body: some View {
        cardSurface
            .padding(.horizontal, surfaceInset)
            .padding(.bottom, surfaceInset)
            .padding(.top, surfaceTopInset)
            .frame(width: surfaceRegionWidth)
            .frame(maxHeight: .infinity)
            #if os(macOS)
                .background {
                    // The gap around a floating card stands over the window's
                    // frame, and moves the window as the frame does.
                    if usesFloatingCardAppearance, presentation.showsSidebar {
                        BrowserWindowTitleBarSurface().accessibilityHidden(true)
                    }
                }
            #endif
            .contentShape(.interaction, .rect)
            #if os(macOS)
                .overlay {
                    // A hidden sidebar tracks nothing, and its tracker would
                    // stay over the page it slid away from, where it would
                    // take the page's cursor updates.
                    if presentation.showsSidebar {
                        // A floating card keeps its hover over a margin of the
                        // page beside it. The tracker never takes hits, so the
                        // page still gets every click and scroll there.
                        // A floating card, which keeps that margin, comes
                        // and goes with the pointer off the sidebar's side.
                        BrowserSurfaceHoverTracker(
                            isRevealedByPointer: isRevealedByPointer,
                            isHeld: isResizing,
                            exitMargin: presentation.exitMargin,
                            exitEdge: pageEdge,
                            hidingEdge: presentation.exitMargin > 0
                                ? (pageEdge == .leading ? .trailing : .leading) : nil,
                            revealHold: BrowserSidebarSlide.chosen.delay(.seconds(CrestMotion.floatingPaneTransition)),
                            onHoverChange: hoverChanged
                        )
                        .padding(pageEdge == .leading ? .leading : .trailing, -presentation.exitMargin)
                        .accessibilityHidden(true)
                    }
                }
            #else
                .onHover(perform: hoverChanged)
            #endif
            .offset(x: hiddenOffset)
            .allowsHitTesting(presentation.showsSidebar)
            .accessibilityHidden(!presentation.showsSidebar)
            .zIndex(
                presentation == .floating
                    ? BrowserRootMetrics.floatingSidebarZIndex
                    : 0
            )
    }

    private var cardSurface: some View {
        content
            // The column's own layout settles at once when the sidebar
            // changes place, and the column moves as one piece with the
            // surface around it: its rows, header and native Space pages
            // take the surface's transition rather than standing still
            // while the card slides in around them.
            .animation(nil, value: presentation)
            .geometryGroup()
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .modifier(
                // The card's inset, corners and shadow change with the card
                // as it docks and lifts, on the motion that moves it, so it
                // settles as one piece rather than jumping into place.
                BrowserSidebarCardSurface(
                    isFloating: usesFloatingCardAppearance,
                    showsShadow: !reduceTransparency,
                    lift: presentation == .floating ? 1 : 0,
                    cornerRadius: BrowserSidebarPresentation.floatingCardCornerRadius(
                        inWindowCornerRadius: windowCornerRadius)
                ) {
                    SpaceBackdropBlend(spaces: spaces, selectedSpace: space) {
                        BrowserFloatingSidebarCardBackground(space: $0)
                    }
                }
            )
            // The cards of its rows and tiles lean on its edge toward the
            // page, whichever side it stands on.
            .browserTabPreviewColumn()
    }

    private var usesFloatingCardAppearance: Bool {
        presentation != .docked
    }

    private var surfaceInset: CGFloat {
        usesFloatingCardAppearance
            ? BrowserSidebarPresentation.floatingCardInset
            : 0
    }

    /// How far a floating card hangs from the window's top: below the bar
    /// along it, so what the bar holds stays in reach. On the Mac the
    /// window's layout places that bar; elsewhere it is the window's top
    /// section while the address bar is on top.
    private var surfaceTopInset: CGFloat {
        guard usesFloatingCardAppearance else { return surfaceInset }
        #if os(macOS)
            return topBarHeight ?? surfaceInset
        #else
            return BrowserDeviceAppearanceStore.shared.addressBarPlacement.showsBarInPageCards
                ? BrowserPageBarMetrics.topSectionHeight : surfaceInset
        #endif
    }

    private var surfaceRegionWidth: CGFloat {
        usesFloatingCardAppearance
            ? BrowserSidebarPresentation.floatingHoverRegionWidth(
                sidebarWidth: width
            )
            : width
    }

    /// The side of the sidebar the page lies on.
    private var pageEdge: HorizontalEdge {
        edge == .leading ? .trailing : .leading
    }

    /// How far a hidden sidebar slides out past its edge. SwiftUI already
    /// mirrors an offset in a right-to-left layout, so it is given towards
    /// the trailing edge.
    private var hiddenOffset: CGFloat {
        guard presentation == .collapsed else { return 0 }
        let distance = surfaceRegionWidth + hiddenClearance
        return edge == .leading ? -distance : distance
    }
}

extension EnvironmentValues {
    /// The place a sidebar the window's stage carries draws itself in: where
    /// it last showed, while the stage slides it away and hides it.
    @Entry var browserSidebarStagedPresentation: BrowserSidebarPresentation?
}

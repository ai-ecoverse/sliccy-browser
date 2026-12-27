import SwiftUI

/// The room a window has, read at once, so a turn never pairs the size of one
/// way with the strips of the other.
private struct MobileSideRoom: Equatable {
    var size = CGSize.zero
    var safeArea = EdgeInsets()
}

/// A narrow window's page, and beside it, while a phone is on its side, the
/// tabs its column opens. It works out whether the bar stands beside the page
/// and tells the page, which keeps its place whichever way the phone is held.
struct MobileSideStage<Page: View, Tabs: View>: View {
    // MARK: - Variables

    let navigation: MobileBrowserNavigationState
    let pages: MobileBrowserPageStore
    /// Whether the phone's camera is on the left, or nil while it is upright.
    let cameraIsOnLeft: Bool?
    let displayHeight: CGFloat
    /// Whether the bar may stand beside this page: one that fills the display,
    /// while the bar's editor is closed.
    let allowsColumn: Bool
    let showsStartPage: Bool
    @ViewBuilder let page: (MobileSideWindow?) -> Page
    @ViewBuilder let tabs: () -> Tabs

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @State private var room = MobileSideRoom()

    var body: some View {
        let side = side
        page(side)
            .overlay { openTabs(beside: side) }
            // The room the page gives the column is safe area to it, as the
            // display's own strip is, so it lays out one way in both. The page
            // takes its new width at once, never step by step.
            .safeAreaPadding(
                side?.form.pageInsets(buttonsAreAway: side?.buttonsAreAway == true, in: layoutDirection)
                    ?? EdgeInsets()
            )
            .background { roomProbe }
            .onChange(of: side == nil, initial: true) { _, standsUpright in
                guard standsUpright else { return }
                navigation.sideColumnIsAway = false
                navigation.sideTabsAreOpen = false
            }
            // The tabs would cover the page another app opened here.
            .onChange(of: navigation.outsideLinkCount) { navigation.sideTabsAreOpen = false }
    }

    // MARK: - Actions - Drawing

    /// The tabs between the column and the page, which a tap on the page
    /// closes. The column stays in reach beside them.
    private func openTabs(beside side: MobileSideWindow?) -> some View {
        ZStack {
            if let side, side.tabsAreOpen {
                let edge = side.form.edge(in: layoutDirection)
                BrowserPlatformCommandPaletteDismissLayer(dismiss: side.closeTabs)
                    .ignoresSafeArea(.container, edges: [.vertical, edge.opposite.edges])
                    .accessibilityHidden(true)
                tabs()
                    .padding(.vertical, MobileSideLayout.tabsInset)
                    .padding(edge.edges, MobileSideLayout.tabsGap)
                    .frame(maxWidth: .infinity, alignment: edge.alignment)
                    .ignoresSafeArea(.container, edges: .vertical)
                    .transition(tabsTransition(from: edge))
            }
        }
        .animation(
            reduceMotion ? CrestMotion.reducedMotionFade : CrestMotion.floatingPane, value: side?.tabsAreOpen == true)
    }

    private func tabsTransition(from edge: HorizontalEdge) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .offset(x: edge.outward(MobileSideLayout.tabsTravel)).combined(with: .opacity)
    }

    // MARK: - Actions - Fitting

    private var side: MobileSideWindow? {
        guard allowsColumn,
            let form = MobileSideForm.fitting(
                isPhone: MobileBrowserRootContent.isPhone, windowSize: room.size, safeArea: room.safeArea,
                displayHeight: displayHeight, placement: controlPlacement, cameraIsOnLeft: cameraIsOnLeft)
        else { return nil }
        return MobileSideWindow(
            form: form, navigation: navigation,
            keepsButtons: showsStartPage || pages.activePage?.sitePermissionRequests.current != nil)
    }

    /// Measures the window without the keyboard, which never turns a phone.
    private var roomProbe: some View {
        Color.clear
            .onGeometryChange(for: MobileSideRoom.self) { proxy in
                MobileSideRoom(size: proxy.size, safeArea: proxy.safeAreaInsets)
            } action: {
                room = $0
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .accessibilityHidden(true)
    }
}

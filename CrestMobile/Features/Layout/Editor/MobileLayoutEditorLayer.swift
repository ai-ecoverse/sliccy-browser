import SwiftUI

/// What the editor of a wide window's layout lays over the window while a
/// person arranges it: the tray where the page was, and one surface that takes
/// every touch, so a piece can move from one place to another under the finger
/// that carries it. The window itself shows the change. It goes over the
/// window's whole room within the safe area, and does nothing otherwise.
struct MobileLayoutEditorLayer: View {
    // MARK: - Types

    /// How wide the device's layout stands the sidebar, and which layout that
    /// is.
    private struct SidebarStand: Equatable {
        let width: CGFloat?
        let revision: Int64?
        /// How often the window was laid out anew.
        let fresh: Int

        /// The width the window takes for its own now that this stands where
        /// `old` did: a starting layout's, or one another change left. What a
        /// carried piece only shows is no change.
        func width(after old: SidebarStand) -> CGFloat? {
            let isChanged = revision != old.revision && width != old.width
            return isChanged || fresh != old.fresh ? width : nil
        }
    }

    // MARK: - Variables

    let model: MobileWindowLayoutModel
    let placement: TouchWindowPlacement
    let context: MobileLayoutPieceContext

    @Environment(\.layoutDirection) private var direction
    @Environment(\.scenePhase) private var scenePhase

    private var session: MobileLayoutEditorSession { model.editing }
    private var browser: BrowserStore { context.model.browser }

    private var sidebarStand: SidebarStand {
        let map = session.map
        let edge = placement.sidebar?.edge
        let isWide = edge.map { map?.isRail($0) == false } ?? false
        return SidebarStand(
            width: isWide ? edge.flatMap { map?.extent(of: $0) } : nil, revision: map?.layout.revision,
            fresh: session.fresh)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            // Counted from the window's own corner, as the ground is. The
            // stack stays, so each thing on it comes in on its own.
            ZStack {
                if session.isActive {
                    stage(ground(proxy))
                }
            }
            .frame(
                width: proxy.size.width + safeArea.leading + safeArea.trailing,
                height: proxy.size.height + safeArea.top + safeArea.bottom
            )
            .offset(x: -safeArea.leading, y: -safeArea.top)
            // Another Space ends the editing, so its ink is one Space's.
            .modifier(
                SpaceForegroundBlend(
                    spaces: browser.shownSpace.map { [$0] } ?? [], selectedSpaceID: browser.shownSpace?.id)
            )
            .modifier(SpaceColorScheme(space: browser.shownSpace))
        }
        .allowsHitTesting(session.isActive)
        .onChange(of: session.isActive, initial: true) { _, isActive in
            guard isActive else { return }
            BrowserAddressFocusDismissal.dismiss()
            context.model.navigation.utilityPresentation.dismiss()
        }
        .onChange(of: sidebarStand) { old, stand in
            if let width = stand.width(after: old) { session.follow(sidebarWidth: width) }
        }
        .onChange(of: session.picked?.edge) { _, edge in
            if let edge, edge == placement.sidebar?.edge { session.showSidebar() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { session.end() }
        }
        .onChange(of: browser.selectedSpaceID) { session.end() }
        .onChange(of: context.spaceIsLocked) { _, isLocked in
            if isLocked { session.end() }
        }
        .onDisappear { session.end() }
        .sensoryFeedback(.impact(weight: .light), trigger: session.carried?.piece.id) { _, id in id != nil }
        .sensoryFeedback(.impact(weight: .light), trigger: session.refusals)
        .sensoryFeedback(.selection, trigger: session.hold?.edit) { _, edit in edit != nil }
    }

    /// The window as the editor sees it, which the session keeps to describe a
    /// piece by.
    private func ground(_ proxy: GeometryProxy) -> MobileLayoutGround {
        let ground = MobileLayoutGround(
            proxy, placement: placement, hidesSidebar: session.hidesSidebar, direction: direction)
        session.stand(on: ground, mostPins: browser.availableSpaces.map(\.shownPins.count).max() ?? 0)
        return ground
    }

    /// Everything the layer draws, from the page's cover to the piece in a
    /// person's hand.
    @ViewBuilder private func stage(_ ground: MobileLayoutGround) -> some View {
        let space = browser.shownSpace
        let (cover, tray) = (ground.cover, ground.tray)
        BrowserWindowAtmosphere(space: space)
            .mask { Rectangle().frame(width: cover.width, height: cover.height).position(cover.middle) }
            .accessibilityHidden(true)
            .transition(.opacity)
        if let column = placement.column, !ground.columnRunsAcross {
            MobileLayoutEditorColumn(column: column, ground: ground, context: context)
                .transition(.opacity)
        }
        MobileLayoutTouches(session: session, ground: ground)
            .onChange(of: ground, initial: true) { _, ground in session.ground = ground }
        MobileLayoutEditorTray(
            model: model, ground: ground, appearance: browser.core.state.deviceAppearance, space: space
        )
        .modifier(CrestBoundaryShake(hits: session.refusals))
        .frame(width: tray.width, height: tray.height)
        .position(tray.middle)
        .transition(
            .scale(scale: CrestMotion.entranceScale, anchor: ground.anchor(at: tray.middle)).combined(with: .opacity))
        if session.carried == nil {
            ForEach(ground.sizableEdges, id: \.self) { edge in
                MobileLayoutEdgeGrip(
                    edge: edge, ground: ground, session: session, sidebarWidth: context.model.sidebarWidthBinding
                )
                .transition(.opacity)
            }
        }
        MobileLayoutRemoveBadge(session: session, ground: ground)
        MobileLayoutPieceGrips(session: session, ground: ground)
        if let carried = session.carried {
            MobileLayoutCarriedPiece(carried: carried, session: session, space: space)
                .transition(.opacity)
        }
    }
}

extension CGRect {
    // MARK: - Actions - Measuring

    fileprivate var middle: CGPoint { CGPoint(x: midX, y: midY) }
}

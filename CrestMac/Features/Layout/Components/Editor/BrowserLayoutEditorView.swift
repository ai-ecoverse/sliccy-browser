import SwiftUI

/// The window's layout in edit mode: every region drawn where it stands, its
/// pieces ready to be picked, dragged, removed or resized, with the editor's
/// controls standing straight on the page's place.
///
/// SwiftUI draws the regions, the tray and the handles; an AppKit canvas
/// draws the pieces and moves them on Core Animation, so carrying one keeps
/// up with the pointer.
///
/// The editor draws the layout itself, so it edits today's layout as well as
/// a customized one. Every change it makes is kept at once, so the window's
/// chrome is already in its new place when the editor closes.
struct BrowserLayoutEditorView: View {
    // MARK: - Static Variables

    static let space = "layoutEditor"

    // MARK: - Variables

    let model: BrowserRootModel
    let session: BrowserLayoutEditorSession
    let commandSurfaceNamespace: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.browserWindowControlsCenterY) private var windowControlsCenterY
    @State private var windowControls = BrowserWindowControlsAnchor()
    @State private var measures = BrowserLayoutEditorMeasures()
    @FocusState private var isFocused: Bool

    // MARK: - Actions - Presentation

    var body: some View {
        if let layout = session.opening ?? session.shown {
            editor(layout)
        }
    }

    private func editor(_ layout: DeviceLayout) -> some View {
        let plan = measures.plan(for: layout)
        return GeometryReader { proxy in
            BrowserRootSidebarContextReader(model: model) { context in
                BrowserLayoutRegionContent(
                    model: model, context: context, plan: plan, windowControls: windowControls,
                    commandSurfaceNamespace: commandSurfaceNamespace
                ) { pieces in
                    let facts = facts(size: proxy.size, extensionPins: pieces.extensionPins)
                    let frame = measure(by: facts)(layout, nil).frame
                    stage(
                        plan: plan, frame: frame, facts: facts,
                        pieces: pieces.editing(takesChanges: session.takesChanges))
                }
            }
        }
        .coordinateSpace(.named(Self.space))
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            session.stage = ($0, layoutDirection)
        }
        .background {
            // The editor keeps every press, so none moves the window.
            BrowserRootBackdrop(space: model.browser.shownSpace, spaces: model.browser.availableSpaces)
                .overlay { BrowserLayoutEditorWindowHold() }
        }
        .ignoresSafeArea()
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear {
            session.begin(over: model)
            isFocused = true
        }
        // Another app in front takes the pointer's release with it.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            session.cancelGesture()
        }
        // A change made elsewhere, in another window's editor, the Layout
        // menu or Settings, ends the drag and starts Undo over.
        .onChange(of: session.shown?.revision) { session.follow() }
        // Tab picks a piece, and past the last goes on to the controls; the
        // arrow keys along its row or column move it, or the button picked in
        // it among its group's, and Delete takes it out; Escape puts one
        // thing away at a time before it closes.
        .onKeyPress(.tab, phases: .down) { press in
            guard session.takesChanges, session.drag == nil else { return .ignored }
            return session.selectNext(backwards: press.modifiers.contains(.shift), wraps: false) ? .handled : .ignored
        }
        .onMoveCommand { direction in
            guard session.drag == nil else { return }
            session.stepSelection(
                backwards: direction == .up || direction == (layoutDirection == .leftToRight ? .left : .right),
                isAcross: direction == .left || direction == .right)
        }
        .onDeleteCommand { session.removeSelection() }
        .onExitCommand(perform: escape)
        // Escape reaches the editor even where nothing in it holds the
        // keyboard.
        .background {
            Button("Close", action: escape)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Customize Layout"))
    }

    private func stage(
        plan: BrowserLayoutPlan, frame: BrowserLayoutEditorFrame, facts: BrowserLayoutEditorFacts,
        pieces: BrowserLayoutPieceContext
    ) -> some View {
        let samples = BrowserLayoutComponentSamples(facts: facts)
        return ZStack(alignment: .topLeading) {
            // A click on the empty canvas lets go of what is picked.
            BrowserLayoutEditorEmptyCanvas(session: session)
            if let side = plan.primary {
                sideRegion(side, in: frame.rect(of: side.region.edge))
            }
            if let side = plan.secondary {
                sideRegion(side, in: frame.rect(of: side.region.edge))
            }
            BrowserLayoutEditorTray(
                model: model, session: session, pieces: pieces.lifted, takesChanges: pieces.takesChanges,
                room: frame.tray.size, samples: samples
            )
            // Carrying a piece leaves the tray's pictures alone.
            .equatable()
            // In the page's place. A piece dropped anywhere on it goes out
            // of the layout.
            .frame(width: frame.tray.width, height: frame.tray.height, alignment: .topLeading)
            .offset(x: frame.tray.minX, y: frame.tray.minY)
            if let shown = session.shown, pieces.takesChanges {
                ForEach(frame.closedEdges(of: shown), id: \.edge.tag) { opening in
                    BrowserLayoutEditorEdgeGrip(session: session, edge: opening.edge)
                        .frame(width: opening.frame.width, height: opening.frame.height)
                        .offset(x: opening.frame.x, y: opening.frame.y)
                }
            }
            BrowserLayoutEditorCanvasView(
                session: session, pieces: pieces.lifted, layout: session.shown,
                measure: measure(by: facts), selection: session.selection, button: session.pickedButton,
                takesChanges: pieces.takesChanges, samples: samples,
                corners: BrowserDeviceAppearanceStore.shared.cornerRadius,
                followsEdge: session.edgeDrag != nil
            )
            .frame(width: frame.size.width, height: frame.size.height)
            if pieces.takesChanges {
                regionHandles(plan: plan, frame: frame)
                ForEach(frame.handledCorners, id: \.tag) { corner in
                    cornerHandle(corner, frame: frame)
                }
            }
        }
        .frame(width: frame.size.width, height: frame.size.height, alignment: .topLeading)
        .modifier(BrowserLayoutGroupPictureLiftLayer())
        // Everything here stands on the Space's colours, so it wears the
        // Space's ink, as the sidebar does.
        .modifier(SpacePagerColorScheme(spaces: pieces.sidebar.availableSpaces, shown: model.browser.shownSpace))
        .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: session.shown)
    }

    /// Puts one thing away, or closes the editor once nothing is left to.
    private func escape() {
        if !session.stepBack() { model.chrome.closeLayoutEditor() }
    }

    // MARK: - Actions - Regions

    /// A side's surface; the canvas draws its section and its pieces.
    private func sideRegion(_ side: BrowserLayoutPlan.Side, in rect: CGRect) -> some View {
        BrowserRootSidebarSurfaceLayer(
            presentation: .docked,
            width: rect.width,
            edge: side.edge,
            space: model.browser.shownSpace,
            reduceTransparency: reduceTransparency,
            spaces: model.browser.availableSpaces,
            isRevealedByPointer: false,
            isResizing: session.edgeDrag?.edge == side.region.edge,
            hoverChanged: { _ in },
            content: { Color.clear }
        )
        .frame(width: rect.width, height: rect.height)
        .offset(x: rect.minX, y: rect.minY)
    }

    /// Whether the piece picked stands within `rect`, a side, and shows
    /// the grabber on its trailing edge that sizes its columns.
    private func sizesColumns(within rect: CGRect) -> Bool {
        guard let id = session.selection, session.pickedButton == nil,
            let placement = session.frames.placement(of: id)
        else { return false }
        return placement.columns != nil && rect.contains(CGPoint(x: placement.frame.midX, y: placement.frame.midY))
    }

    /// The handle on each open region's inner edge, which drags a side's width
    /// or a bar's rows. Clicked, it picks its region. A region its handle's
    /// drag has closed keeps the handle, at the window's edge, so the drag can
    /// open it again.
    private func regionHandles(plan: BrowserLayoutPlan, frame: BrowserLayoutEditorFrame) -> some View {
        let drag = session.edgeDrag
        let edges = LayoutEdge.all.filter { edge in
            plan.region(along: edge) != nil || (drag?.edge == edge && drag?.opens == false)
        }
        return ZStack(alignment: .topLeading) {
            ForEach(edges, id: \.tag) { edge in
                if let region = plan.region(along: edge) ?? session.shown?.regions.first(where: { $0.edge == edge }) {
                    // A piece picked down the side sizes its columns from its
                    // own trailing edge, a few points in, so the side's
                    // steps aside.
                    let stepsAside = edge.isSide && sizesColumns(within: frame.rect(of: edge))
                    BrowserLayoutEditorRegionHandle(
                        session: session, region: region, depth: frame.depth(of: edge)
                    )
                    .position(frame.handle(along: edge))
                    .opacity(stepsAside ? 0 : 1)
                    .allowsHitTesting(!stepsAside)
                }
            }
        }
        .frame(width: frame.size.width, height: frame.size.height, alignment: .topLeading)
    }

    /// The handle at `corner`'s inner tip, which gives the corner to its
    /// side, its bar or itself, and clicked, picks it.
    private func cornerHandle(_ corner: LayoutCorner, frame: BrowserLayoutEditorFrame) -> some View {
        BrowserLayoutEditorCornerHandle(session: session, corner: corner, owner: frame.owners[corner] ?? .side) {
            owner in
            session.give(corner, to: owner)
        }
        .position(frame.handle(of: corner))
    }

    // MARK: - Actions - Measuring

    /// What the core stands any layout by in a window `size` large, whose
    /// shown Space has `extensionPins` extensions pinned.
    private func facts(size: CGSize, extensionPins: Int) -> BrowserLayoutEditorFacts {
        BrowserLayoutEditorFacts(
            browser: model.browser, size: size, sidebarWidth: model.sidebarWidth, titleLine: windowControlsCenterY,
            extensionPins: extensionPins)
    }

    /// Where any layout stands in the editor, which the canvas asks of each
    /// draft it draws while a piece is carried or sized, with the piece whose
    /// edge follows its grabber as long as it reaches.
    private func measure(by facts: BrowserLayoutEditorFacts) -> BrowserLayoutEditorCanvas.Measuring {
        let (measures, session) = (measures, session)
        return { @MainActor layout, stretch in
            measures.measure(
                facts.standing(layout, stretch: stretch, edge: session.edgeDrag, drag: session.drag),
                by: facts)
        }
    }
}

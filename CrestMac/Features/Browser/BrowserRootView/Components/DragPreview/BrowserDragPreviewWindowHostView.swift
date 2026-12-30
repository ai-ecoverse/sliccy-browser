import AppKit
import SwiftUI

/// Owns the transparent child window everything travelling on the pointer is
/// drawn in — a lifted sidebar row, a carried Split View card — for as long as it
/// is travelling.
///
/// A child window rather than an overlay view, because the thing it has to beat
/// is not a SwiftUI sibling. The page is a `WKWebView`, an `NSView` subtree
/// inside the same hosting view, and AppKit composites view subtrees above
/// everything SwiftUI draws in that host regardless of `zIndex`. Ordering is
/// only decided in SwiftUI's favour one level up, between windows: a child
/// window ordered above its parent paints above the parent's entire content,
/// web views included. It is also what AppKit's own dragging session used before
/// this release replaced it, for exactly this reason.
///
/// It takes the preview at the lift rather than at the page boundary. Handing a
/// travelling preview between two hosts leaves it clipped everywhere it is drawn
/// by the losing one — not only over the page, but by window chrome, by the
/// insets around the content area, and by whatever a view transition is passing
/// through at that moment. One owner for the whole lift has no such seam.
///
/// The window is inert. It ignores mouse events, never becomes key, casts no
/// shadow, and grows beyond the parent to contain a preview carried outside
/// it. The drawing canvas keeps the parent's coordinates. Clicks, scrolls,
/// and hovers reach the page underneath as if it were not there.
///
/// This view is the drag's presentation and nothing else: it holds no drag state
/// and makes no decisions about when a lift floats. The reorder state answers
/// that, SwiftUI hands the answer down, and this view puts a window around it.
@MainActor
final class BrowserDragPreviewWindowHostView: NSView {
    // MARK: - Static Variables

    /// Generous padding around the browser window, as far as its screen
    /// reaches, so dragging a sidebar tab near the left, top, or bottom edges
    /// never triggers `panel.setFrame` or synchronous SwiftUI relayouts while
    /// the pointer moves.
    private static let panelOverhangX: CGFloat = 360
    private static let panelOverhangY: CGFloat = 200
    /// The longest the panel holds a landing that neither flies nor ends,
    /// well past the reorder state's own backstop for one that flew.
    private static let landingExpiration: Duration = .seconds(2)

    // MARK: - Variables

    /// What to draw, or `nil` to take the window down.
    var content: BrowserDragPreviewWindowContent? {
        didSet {
            guard content != oldValue else { return }
            apply()
        }
    }

    private var presentation: BrowserDragPreviewWindowPresentation?
    private var panel: NSPanel?
    private var panelObserver: NSObjectProtocol?
    private var hostingView: NSHostingView<BrowserDragPreviewWindowFloatingContent>?
    /// The parts a carried tab floats out of a row, over the lift's art in
    /// a layer of their own, so tall art never hides the part the pointer is
    /// over: they stand still in the window while the art's layer follows
    /// the pointer and flies to land.
    private var partsView: NSHostingView<BrowserDragPreviewWindowFloatingParts>?
    private var windowObservers: [NSObjectProtocol] = []
    private weak var sidebarReorder: BrowserSidebarReorderState?
    private var pointerObserverID: UUID?
    private var renderedSidebarPointer: CGPoint = .zero
    private var renderedDrawingBounds: CGRect = .zero
    private var liveSidebarPointer: CGPoint = .zero
    /// The unclamped panel frame last requested from AppKit. Comparing against
    /// this instead of `panel.frame` avoids infinite `setFrame` loops when
    /// AppKit clamps the panel's top edge below the menu bar on tall windows.
    private var lastRequestedPanelFrame: CGRect = .zero
    /// The frame of the screen the panel was last asked onto.
    private var lastPanelScreenFrame: CGRect?
    /// The surface whose landing the panel holds. A landing stays with the
    /// surface that dropped it while the panel goes on to follow another, as
    /// it does when the Space manager's cards let go of a row and the
    /// window's sidebar takes their place mid-landing.
    private weak var landingOwner: BrowserSidebarReorderState?
    private var landingID: UUID?
    private var landingExpiration: Task<Void, Never>?
    private var landingHandoff: CADisplayLink?
    private var landingFrames = 0
    private var landingReady = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observeParentWindow()
        apply()
    }

    /// Takes the preview window down and stops observing. Safe to call twice.
    func teardown() {
        stopObservingParentWindow()
        teardownPreviewOnly()
        connect(nil)
    }

    func connect(_ reorder: BrowserSidebarReorderState?) {
        guard sidebarReorder !== reorder else { return }
        if let pointerObserverID {
            sidebarReorder?.removePointerObserver(pointerObserverID)
            self.pointerObserverID = nil
        }
        if let previous = sidebarReorder, previous !== landingOwner, previous.landing.presenter === self {
            previous.landing.presenter = nil
        }
        sidebarReorder = reorder
        reorder?.landing.presenter = self
        if let reorder {
            pointerObserverID = reorder.addPointerObserver { [weak self] pointer in
                self?.sidebarPointerDidMove(pointer)
            }
        }
    }

    private func apply() {
        // Keep the painted preview while SwiftUI replaces the source pane
        // during the commit and while its layer travels to the slot.
        guard landingID == nil else { return }
        guard let content, let parent = window, parent.isKeyWindow else {
            hidePreviewOnly()
            return
        }
        let sourceFrame = parent.convertToScreen(contentRect(of: parent))
        let drawingBounds = content.drawingBounds
        let previewFrame = CGRect(
            x: sourceFrame.minX + drawingBounds.minX,
            y: sourceFrame.maxY - drawingBounds.maxY,
            width: drawingBounds.width, height: drawingBounds.height)
        let paddedSource = sourceFrame.insetBy(dx: -Self.panelOverhangX, dy: -Self.panelOverhangY)
        let screen = Self.screen(holding: previewFrame) ?? parent.screen
        let desiredFrame = Self.placeable(paddedSource.union(previewFrame), on: screen)
        let existingPanel = self.panel
        // Grow monotonically during a drag rather than shrinking/resizing on
        // every pointer step near a window edge, but only on one screen: a
        // panel reaching onto a second one is one AppKit moves.
        let frame =
            existingPanel != nil && !lastRequestedPanelFrame.isEmpty && lastPanelScreenFrame == screen?.frame
            ? lastRequestedPanelFrame.union(desiredFrame) : desiredFrame
        lastPanelScreenFrame = screen?.frame
        let panel = existingPanel ?? makePanel(for: parent, frame: frame)
        panel.appearance = parent.effectiveAppearance
        if lastRequestedPanelFrame != frame {
            lastRequestedPanelFrame = frame
            if panel.frame != frame {
                panel.setFrame(frame, display: false)
            }
        }
        // AppKit keeps a window's top edge below the menu bar, so a panel
        // asked to reach above it, as one around a pinned tab near the top of
        // the screen is, sits lower than asked. The canvas follows where the
        // panel is, or the preview would draw that far below the pointer.
        if let presentation {
            let needsLayerReset =
                hostingView?.layer.map {
                    !CATransform3DIsIdentity($0.transform) || $0.opacity != 1 || $0.animationKeys() != nil
                } ?? false
            presentation.content = content
            presentation.canvasFrame = Self.canvasFrame(of: sourceFrame, in: panel.frame)
            showFloatingParts(of: content, in: presentation)
            if case .sidebarLift(let sidebar) = content {
                renderedSidebarPointer = sidebar.lift.presentationPointer
                renderedDrawingBounds = drawingBounds
                liveSidebarPointer = renderedSidebarPointer
            }
            if let hostingView {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                if needsLayerReset || panel.parent !== parent {
                    resetHostingLayer(hostingView)
                }
                if needsLayerReset {
                    hostingView.layoutSubtreeIfNeeded()
                }
                CATransaction.commit()
            }
        } else {
            let presentation = BrowserDragPreviewWindowPresentation(
                content: content, canvasFrame: Self.canvasFrame(of: sourceFrame, in: panel.frame))
            showFloatingParts(of: content, in: presentation)
            self.presentation = presentation
            if case .sidebarLift(let sidebar) = content {
                renderedSidebarPointer = sidebar.lift.presentationPointer
                renderedDrawingBounds = drawingBounds
                liveSidebarPointer = renderedSidebarPointer
            }
            let hostingView = NSHostingView(
                rootView: BrowserDragPreviewWindowFloatingContent(presentation: presentation))
            let partsView = NSHostingView(rootView: BrowserDragPreviewWindowFloatingParts(presentation: presentation))
            let canvas = NSView(frame: CGRect(origin: .zero, size: panel.frame.size))
            canvas.wantsLayer = true
            for view in [hostingView, partsView] as [NSView] {
                view.wantsLayer = true
                view.frame = canvas.bounds
                view.autoresizingMask = [.width, .height]
                canvas.addSubview(view)
            }
            panel.contentView = canvas
            self.hostingView = hostingView
            self.partsView = partsView
        }
        if panel.parent !== parent {
            partsView?.layoutSubtreeIfNeeded()
            hostingView?.layoutSubtreeIfNeeded()
            parent.addChildWindow(panel, ordered: .above)
            presentation?.canvasFrame = Self.canvasFrame(of: sourceFrame, in: panel.frame)
        }
    }

    /// Shows the parts `content` floats out of a row, still in the window,
    /// in `presentation`, or none where it floats none.
    private func showFloatingParts(
        of content: BrowserDragPreviewWindowContent, in presentation: BrowserDragPreviewWindowPresentation
    ) {
        let (parts, reducesMotion) = content.floatingParts
        if presentation.reducesMotion != reducesMotion { presentation.reducesMotion = reducesMotion }
        if presentation.floatingParts != parts { presentation.floatingParts = parts }
    }

    /// Takes the floated parts away at once, as the panel goes.
    private func dropFloatingParts() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { presentation?.floatingParts = nil }
    }

    private func resetHostingLayer(_ hostingView: NSView) {
        guard let layer = hostingView.layer else { return }
        layer.removeAllAnimations()
        layer.transform = CATransform3DIdentity
        layer.opacity = 1
        if let canvas = hostingView.superview {
            hostingView.frame = canvas.bounds
            layer.position = CGPoint(
                x: canvas.bounds.minX + canvas.bounds.width * layer.anchorPoint.x,
                y: canvas.bounds.minY + canvas.bounds.height * layer.anchorPoint.y
            )
        }
    }

    /// Translates the floating sidebar preview directly on the GPU layer as
    /// the pointer moves, avoiding per-pixel SwiftUI rebuilds and `NSPanel`
    /// layouts while keeping full-window bounds expansion when dragging outside.
    private func sidebarPointerDidMove(_ pointer: CGPoint) {
        guard landingID == nil,
            let panel,
            let parent = window,
            parent.isKeyWindow,
            let hostingView,
            let canvas = hostingView.superview,
            let presentation,
            case .sidebarLift(let shown) = presentation.content
        else { return }
        var updatedLift = shown.lift
        updatedLift.pointer = pointer
        let targetPointer = updatedLift.presentationPointer
        liveSidebarPointer = targetPointer

        let dx = targetPointer.x - renderedSidebarPointer.x
        let dy = targetPointer.y - renderedSidebarPointer.y
        let sourceFrame = parent.convertToScreen(contentRect(of: parent))
        let drawingBounds = renderedDrawingBounds.offsetBy(dx: dx, dy: dy)
        let previewFrame = CGRect(
            x: sourceFrame.minX + drawingBounds.minX,
            y: sourceFrame.maxY - drawingBounds.maxY,
            width: drawingBounds.width,
            height: drawingBounds.height
        )
        let coverageFrame = lastRequestedPanelFrame.isEmpty ? panel.frame : lastRequestedPanelFrame
        if coverageFrame.contains(previewFrame) {
            let sign: CGFloat = canvas.isFlipped ? 1 : -1
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            hostingView.layer?.transform = CATransform3DMakeTranslation(dx, dy * sign, 0)
            CATransaction.commit()
        } else {
            let updatedContent = BrowserSidebarLiftPreviewContent(
                subject: shown.subject,
                favicons: shown.favicons,
                lift: updatedLift,
                reduceMotion: shown.reduceMotion,
                selectedTabID: shown.selectedTabID,
                loadedTabIDs: shown.loadedTabIDs
            )
            self.content = .sidebarLift(updatedContent)
        }
    }

    /// The screen the middle of `frame` lies on, if any.
    private static func screen(holding frame: CGRect) -> NSScreen? {
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(middle) }
    }

    /// As much of `frame` as AppKit lets a panel take on `screen`: nothing
    /// past the screen's edges, onto another display, or above its menu bar.
    /// AppKit moves a panel asked for more as it orders it in, by as much as
    /// it reaches over, and everything drawn in it with it.
    private static func placeable(_ frame: CGRect, on screen: NSScreen?) -> CGRect {
        guard let screen else { return frame }
        var room = screen.frame
        room.size.height = screen.visibleFrame.maxY - room.minY
        let placed = frame.intersection(room)
        return placed.isNull || placed.isEmpty ? frame : placed
    }

    /// Where the parent's content area, at `sourceFrame` on screen, lies in a
    /// panel at `panelFrame`, from the panel's top-left corner.
    private static func canvasFrame(of sourceFrame: CGRect, in panelFrame: CGRect) -> CGRect {
        CGRect(
            x: sourceFrame.minX - panelFrame.minX, y: panelFrame.maxY - sourceFrame.maxY,
            width: sourceFrame.width, height: sourceFrame.height)
    }

    /// The parent's content area, in the parent's own coordinates.
    ///
    /// The browser window uses a full-size content view, so this is also the
    /// space the drag reports its pointer in: a preview placed at the drag's
    /// global origin inside the panel lands where the row would have been drawn.
    private func contentRect(of parent: NSWindow) -> CGRect {
        parent.contentView?.frame ?? CGRect(origin: .zero, size: parent.frame.size)
    }

    private func makePanel(for parent: NSWindow, frame: CGRect) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.animationBehavior = .none
        self.panel = panel
        panelObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panelDidMove() }
        }
        return panel
    }

    /// Keeps the canvas where the parent's content lies in the panel, should
    /// AppKit move the panel from where it was asked to be.
    private func panelDidMove() {
        guard let panel, let parent = window, let presentation else { return }
        let canvasFrame = Self.canvasFrame(of: parent.convertToScreen(contentRect(of: parent)), in: panel.frame)
        if presentation.canvasFrame != canvasFrame { presentation.canvasFrame = canvasFrame }
    }

    /// Orders the warm preview panel out between drags without destroying its
    /// `NSPanel` and `NSHostingView`, eliminating pickup hitch on subsequent drags.
    private func hidePreviewOnly() {
        landingHandoff?.invalidate()
        landingHandoff = nil
        landingExpiration?.cancel()
        landingExpiration = nil
        let ended = landingID
        let owner = landingOwner
        landingID = nil
        landingOwner = nil
        if let ended { owner?.landing.finish(ended) }
        if let owner, owner !== sidebarReorder, owner.landing.presenter === self { owner.landing.presenter = nil }
        renderedSidebarPointer = .zero
        renderedDrawingBounds = .zero
        liveSidebarPointer = .zero
        lastRequestedPanelFrame = .zero
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        presentation?.content = nil
        dropFloatingParts()
        if let hostingView {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            resetHostingLayer(hostingView)
            CATransaction.commit()
        }
    }

    private func teardownPreviewOnly() {
        hidePreviewOnly()
        guard let panel else { return }
        if let panelObserver { NotificationCenter.default.removeObserver(panelObserver) }
        panelObserver = nil
        panel.contentView = nil
        hostingView = nil
        partsView = nil
        presentation = nil
        self.panel = nil
        lastRequestedPanelFrame = .zero
    }

    /// A window that closes, moves, or resizes mid-drag must not leave a preview
    /// floating over the desktop.
    private func observeParentWindow() {
        stopObservingParentWindow()
        guard let parent = window else { return }
        let center = NotificationCenter.default
        windowObservers = [
            center.addObserver(
                forName: NSWindow.willCloseNotification,
                object: parent,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.teardownPreviewOnly() }
            },
            center.addObserver(
                forName: NSWindow.didResizeNotification,
                object: parent,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.apply() }
            },
            center.addObserver(
                forName: NSWindow.didMoveNotification,
                object: parent,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.apply() }
            },
            center.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: parent,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.teardownPreviewOnly() }
            },
        ]
    }

    private func stopObservingParentWindow() {
        for observer in windowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowObservers.removeAll()
    }
}

extension BrowserDragPreviewWindowHostView: BrowserSidebarLandingPresenter {
    // MARK: - Actions - Landing

    func retainPreview(
        for landing: BrowserSidebarReorderLanding, of item: BrowserSidebarReorderItem,
        from reorder: BrowserSidebarReorderState
    ) -> Bool {
        guard let presentation, case .sidebarLift(let shown) = presentation.content, shown.lift.item.id == item.id
        else { return false }
        landingID = landing.id
        landingOwner = reorder
        // The parts floated out of a row go back into it as the lift lands.
        presentation.floatingParts = nil
        // Nothing the panel draws may outlast a landing whose surface never
        // flies or ends it.
        let id = landing.id
        landingExpiration?.cancel()
        landingExpiration = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.landingExpiration)
            guard !Task.isCancelled else { return }
            self?.removeLanding(id)
        }
        return true
    }

    func animateLanding(_ landing: BrowserSidebarReorderLanding) -> Bool {
        guard let presentation, case .sidebarLift(let shown) = presentation.content,
            landingID == landing.id,
            let hostingView, let canvas = hostingView.superview, let layer = hostingView.layer
        else { return false }

        landingReady = false
        landingFrames = 0
        let timing = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
        var animations: [CAAnimation] = []
        var travelDistance: CGFloat = 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let sign: CGFloat = canvas.isFlipped ? 1 : -1
        let translatedDX = liveSidebarPointer.x - renderedSidebarPointer.x
        let translatedDY = liveSidebarPointer.y - renderedSidebarPointer.y
        if translatedDX != 0 || translatedDY != 0 || !CATransform3DIsIdentity(layer.transform) {
            layer.transform = CATransform3DIdentity
            layer.position = CGPoint(
                x: layer.position.x + translatedDX,
                y: layer.position.y + translatedDY * sign
            )
            renderedSidebarPointer = liveSidebarPointer
        }
        if !shown.reduceMotion {
            let origin = liveSidebarPointer
            let destination =
                landing.joinsSurface
                ? CGPoint(x: landing.frame.midX, y: landing.frame.midY)
                : shown.subject.landedPointer(of: shown.lift, in: landing.frame, pinnedSize: shown.lift.pinnedTileSize)
            travelDistance = hypot(destination.x - origin.x, destination.y - origin.y)
            let canvasPoint = CGPoint(
                x: presentation.canvasFrame.minX + origin.x, y: presentation.canvasFrame.minY + origin.y)
            let anchorY = canvas.isFlipped ? canvasPoint.y : canvas.bounds.height - canvasPoint.y
            let scale = landingScale(shown, in: landing)
            let end = CGPoint(
                x: layer.position.x + destination.x - origin.x + (1 - scale.width) * (canvasPoint.x - layer.position.x),
                y: layer.position.y + (destination.y - origin.y) * sign + (1 - scale.height)
                    * (anchorY - layer.position.y)
            )
            let position = CABasicAnimation(keyPath: "position")
            position.fromValue = layer.position
            position.toValue = end
            animations.append(position)
            layer.position = end

            let transform = CABasicAnimation(keyPath: "transform")
            let targetTransform = CATransform3DScale(layer.transform, scale.width, scale.height, 1)
            transform.fromValue = NSValue(caTransform3D: layer.transform)
            transform.toValue = NSValue(caTransform3D: targetTransform)
            animations.append(transform)
            layer.transform = targetTransform
        }
        // Scale landing duration by actual travel distance so dropping a tab
        // directly into its open gap snaps crisply (~75 ms) without a sluggish
        // 150 ms tail, while longer throws still glide smoothly (up to 120 ms).
        let duration: TimeInterval =
            if shown.reduceMotion {
                0.08
            } else {
                0.075 + min(1, Double(travelDistance) / 140.0) * 0.045
            }
        if shown.reduceMotion || landing.joinsSurface {
            let opacity = CABasicAnimation(keyPath: "opacity")
            opacity.fromValue = layer.opacity
            opacity.toValue = Float.zero
            animations.append(opacity)
            layer.opacity = 0
        }
        for animation in animations {
            animation.duration = duration
            animation.timingFunction = timing
        }
        let flight = CAAnimationGroup()
        flight.animations = animations
        flight.duration = duration
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in self?.arrive(landing) }
        }
        layer.add(flight, forKey: "sidebarLanding")
        CATransaction.commit()

        if shown.reduceMotion {
            Task { @MainActor [weak landingOwner] in
                landingOwner?.landing.reveal(landing.id)
            }
        }
        return true
    }

    /// Removes the lift's magnification as the art settles against the slot.
    private func landingScale(_ shown: BrowserSidebarLiftPreviewContent, in landing: BrowserSidebarReorderLanding)
        -> CGSize
    {
        let lift = shown.lift
        let size = shown.subject.artSize(of: lift, rowWidth: lift.rowWidth, pinnedSize: lift.pinnedTileSize)
        let lifted = shown.subject.scale(artSize: size, landedFrame: nil, reduceMotion: false)
        if landing.joinsSurface {
            let fit = min(1, landing.frame.width / max(1, size.width), landing.frame.height / max(1, size.height))
            return CGSize(width: fit / lifted.width, height: fit / lifted.height)
        }
        let resting = shown.subject.scale(artSize: size, landedFrame: landing.frame, reduceMotion: false)
        return CGSize(width: resting.width / lifted.width, height: resting.height / lifted.height)
    }

    func landingRowIsReady(_ id: UUID) {
        guard landingID == id else { return }
        landingReady = true
    }

    func removeLanding(_ id: UUID) {
        guard landingID == id else { return }
        if case .sidebarLift? = content { content = nil }
        hidePreviewOnly()
        apply()
    }

    private func arrive(_ landing: BrowserSidebarReorderLanding) {
        guard landingID == landing.id else { return }
        guard let screen = window?.screen, !landing.joinsSurface else {
            finish(landing.id)
            return
        }
        landingOwner?.landing.reveal(landing.id)
        let link = screen.displayLink(target: self, selector: #selector(advanceLandingHandoff))
        link.add(to: .main, forMode: .common)
        landingHandoff = link
    }

    @objc private func advanceLandingHandoff(_ link: CADisplayLink) {
        guard let id = landingID else { return }
        landingFrames += 1
        // Give the revealed row one display turn before ordering the cover out.
        // A row outside the visible band may never report its geometry.
        if (landingReady && landingFrames >= 1) || landingFrames >= 2 {
            finish(id)
        }
    }

    /// Ends the landing with the surface that dropped it, and takes the
    /// preview down even where that surface no longer holds it.
    private func finish(_ id: UUID) {
        landingOwner?.landing.finish(id)
        removeLanding(id)
    }
}

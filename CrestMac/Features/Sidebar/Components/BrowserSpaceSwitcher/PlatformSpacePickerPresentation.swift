import AppKit
import QuartzCore
import SwiftUI

/// Preserves the shared icon buttons while moving their highlight and native
/// scroll viewport with the page layers' actual presentation.
struct PlatformSpacePickerPresentation: NSViewRepresentable {
    let presentation: SpacePagerPresentation
    let style: CrestSpaceIconPickerStyle
    let spaces: [BrowserSpaceIdentity]
    let selectedSpaceID: UUID?
    let frames: [UUID: CGRect]
    /// Whether the selection and a group's outline are drawn. Dots show both
    /// by their shade instead, while the lane still follows the pager.
    var drawsHighlight = true

    func makeNSView(context: Context) -> SpacePickerPresentationView {
        SpacePickerPresentationView()
    }

    func updateNSView(_ view: SpacePickerPresentationView, context: Context) {
        view.update(
            presentation: presentation, style: style, spaces: spaces,
            selectedSpaceID: selectedSpaceID, frames: frames, drawsHighlight: drawsHighlight,
            lane: context.environment.spacePickerLane, layoutDirection: context.environment.layoutDirection)
    }

    static func dismantleNSView(_ view: SpacePickerPresentationView, coordinator: ()) {
        view.disconnect()
    }
}

@MainActor
final class SpacePickerPresentationView: NSView, SpacePickerLaneMover {

    /// The soft highlight across the group of the selected Space, under the
    /// selector.
    private let groupOutline = CAShapeLayer()
    private let highlight = CAShapeLayer()
    private var outline = SpacePickerGroupOutline(profileIDs: [])
    private var presentation: SpacePagerPresentation?
    private var style = CrestSpaceIconPickerStyle.compact
    private weak var clipView: NSClipView?
    /// Hears which Spaces the lane hides at each end, and the direction its
    /// Spaces run in.
    private weak var lane: SpacePickerLane?
    private var layoutDirection = LayoutDirection.leftToRight
    private var laneSettlingScheduled = false
    /// Whether the lane took another width since it last settled.
    private var centersOnceSettled = false
    private var spaceIDs: [UUID] = []
    private var frames: [UUID: CGRect] = [:]
    /// The selector's color over each Space's sidebar, and the group
    /// highlight's, from the picker's tone over it.
    private var colors: [UUID: NSColor] = [:]
    private var groupColors: [UUID: NSColor] = [:]
    private var lastSnapshot: SpacePagerPresentation.Snapshot?
    private var scrollSegment: SpacePickerScrollProgress?
    private var activeTransition: SpacePagerSettlement?
    private var isObserving = false
    private var connectionScheduled = false
    /// How wide the lane and the Spaces in it were when the shown Space was
    /// last centered.
    private var lastViewportWidth: CGFloat = 0
    private var lastContentWidth: CGFloat = 0
    private var needsInitialPosition = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.addSublayer(groupOutline)
        layer?.addSublayer(highlight)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { return nil }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { disconnect() } else { connectSoon() }
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        if superview == nil { disconnect() } else { connectSoon() }
    }

    override func layout() {
        super.layout()
        keepSelectionInView()
    }

    /// The Spaces keep their width as the lane they scroll in narrows, so only
    /// the lane says that it did. What the lane scrolls widens for a new Space
    /// only once that Space has been drawn here, so it says so itself.
    @objc private func laneDidResize(_ notification: Notification) {
        keepSelectionInView()
    }

    @objc private func laneDidScroll(_ notification: Notification) {
        settleLaneSoon()
    }

    /// Reads the lane once whatever moves it is done, so the reading is of
    /// where the lane came to rest and never of a step on the way there. As
    /// it widens what the lane scrolls, SwiftUI may set where the lane stands
    /// after the shown Space was centered, so that is done again here.
    private func settleLaneSoon() {
        guard !laneSettlingScheduled else { return }
        laneSettlingScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            laneSettlingScheduled = false
            if centersOnceSettled {
                centersOnceSettled = false
                centerSelection()
            }
            readLane()
        }
    }

    /// Tells the picker's arrows which Spaces the lane hides at each end.
    private func readLane() {
        guard let lane, let clipView, let document = clipView.documentView,
            let segment = spaceIDs.first.flatMap({ frames[$0] }), segment.width > 0
        else { return }
        // The native lane counts from its left, and the Spaces from its
        // leading end.
        var visible = clipView.bounds.offsetBy(dx: -document.bounds.minX, dy: 0)
        if layoutDirection == .rightToLeft { visible.origin.x = document.bounds.width - visible.maxX }
        lane.read(
            BrowserSpacePickerOverflow(
                visibleRect: visible, contentWidth: document.bounds.width, spaceCount: spaceIDs.count,
                segmentWidth: segment.width, style: style))
    }

    /// Scrolls the lane until the Space at `index` stands at its `edge`.
    func bring(_ index: Int, to edge: HorizontalEdge, animation: Animation?) {
        guard let clipView, let document = clipView.documentView, spaceIDs.indices.contains(index),
            let frame = frames[spaceIDs[index]]
        else { return }
        let segment = document.convert(frame, from: self)
        let atLeft = (edge == .leading) == (layoutDirection == .leftToRight)
        let minimum = document.bounds.minX
        let maximum = max(minimum, document.bounds.maxX - clipView.bounds.width)
        let offset = min(maximum, max(minimum, atLeft ? segment.minX : segment.maxX - clipView.bounds.width))
        guard let animation else { return scroll(to: offset) }
        NSAnimationContext.animate(animation) {
            clipView.animator().setBoundsOrigin(CGPoint(x: offset, y: clipView.bounds.minY))
        }
    }

    /// Centers the shown Space again once the lane, or what it scrolls, has
    /// another width.
    private func keepSelectionInView() {
        guard let clipView else { return }
        let contentWidth = clipView.documentView?.frame.width ?? 0
        guard lastViewportWidth != clipView.bounds.width || lastContentWidth != contentWidth else { return }
        lastViewportWidth = clipView.bounds.width
        lastContentWidth = contentWidth
        centersOnceSettled = true
        centerSelection()
        settleLaneSoon()
    }

    private func centerSelection() {
        needsInitialPosition = true
        if let snapshot = lastSnapshot, snapshot.phase == .idle {
            receive(snapshot)
        }
    }

    private func follow(_ clipView: NSClipView?) {
        guard self.clipView !== clipView else { return }
        for name in [NSView.frameDidChangeNotification, NSView.boundsDidChangeNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
        self.clipView = clipView
        guard let clipView else { return }
        for view in [clipView, clipView.documentView].compactMap(\.self) {
            view.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(laneDidResize), name: NSView.frameDidChangeNotification, object: view)
        }
        clipView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(laneDidScroll), name: NSView.boundsDidChangeNotification, object: clipView)
    }

    func update(
        presentation: SpacePagerPresentation, style: CrestSpaceIconPickerStyle, spaces: [BrowserSpaceIdentity],
        selectedSpaceID: UUID?, frames: [UUID: CGRect], drawsHighlight: Bool, lane: SpacePickerLane?,
        layoutDirection: LayoutDirection
    ) {
        if self.presentation !== presentation {
            disconnect()
            self.presentation = presentation
        }
        self.style = style
        self.lane = lane
        lane?.mover = self
        self.layoutDirection = layoutDirection
        // The layers keep their places as the pager moves; only whether
        // they show changes.
        layer?.opacity = drawsHighlight ? 1 : 0
        let ids = spaces.map(\.id)
        if spaceIDs != ids {
            lastSnapshot = nil
            scrollSegment = nil
            needsInitialPosition = true
        }
        spaceIDs = ids
        outline = SpacePickerGroupOutline(profileIDs: spaces.map(\.profileID))
        if self.frames != frames { needsInitialPosition = true }
        self.frames = frames
        let appearance: ColorScheme =
            effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
        colors = [:]
        groupColors = [:]
        for space in spaces {
            let tone: CrestSpaceIconPickerTone =
                space.paint.tone(over: appearance).readsLight ? .onDark : .onLight
            colors[space.id] = NSColor(white: 1, alpha: tone.selector)
            groupColors[space.id] = NSColor(white: 1, alpha: tone.group)
        }
        if let snapshot = presentation.snapshot, snapshot.order(of: ids, id: { $0 }) != nil {
            receive(snapshot)
        } else if let selectedSpaceID, let index = ids.firstIndex(of: selectedSpaceID) {
            drawHighlight(at: CGFloat(index))
        }
        connectSoon()
        settleLaneSoon()
    }

    private func connectSoon() {
        guard !connectionScheduled else { return }
        connectionScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            connectionScheduled = false
            guard window != nil, let scrollView = enclosingScrollView else { return }
            if clipView !== scrollView.contentView { needsInitialPosition = true }
            follow(scrollView.contentView)
            if !isObserving {
                isObserving = true
                presentation?.observe(owner: self) { [weak self] in self?.receive($0) }
            }
            if needsInitialPosition, let snapshot = presentation?.snapshot, snapshot.phase == .idle {
                receive(snapshot)
            }
        }
    }

    private func receive(_ snapshot: SpacePagerPresentation.Snapshot) {
        guard snapshot.order(of: spaceIDs, id: { $0 }) != nil, snapshot.position.isFinite else { return }
        // Core Animation owns the complete release. Reinstalling from sampled
        // positions would turn a delayed callback into the visible catch-up jump.
        if let transition = snapshot.transition, activeTransition == transition { return }
        // A jump between Spaces far apart moves the pager along another order;
        // the selection travels between the icons where they stand.
        let published = snapshot
        let snapshot = SpacePagerPresentation.Snapshot(
            generation: published.generation, spaceIDs: spaceIDs,
            position: published.place(published.position, among: spaceIDs), phase: published.phase,
            destinationID: published.destinationID, transition: published.transition)
        let previous = lastSnapshot
        lastSnapshot = snapshot
        let visibleScrollOffset =
            activeTransition == nil
            ? clipView?.bounds.minX : clipView?.layer?.presentation()?.bounds.minX ?? clipView?.bounds.minX
        highlight.removeAllAnimations()
        groupOutline.removeAllAnimations()
        clipView?.layer?.removeAnimation(forKey: "spaceTransition.bounds.origin")
        activeTransition = nil
        if let visibleScrollOffset, snapshot.phase != .idle { scroll(to: visibleScrollOffset) }
        drawHighlight(at: snapshot.position)

        if snapshot.phase == .idle {
            if let scrollSegment, !needsInitialPosition, previous?.phase != .idle,
                snapshot.destinationID == scrollSegment.destinationID
            {
                advanceScroll(scrollSegment, position: snapshot.position)
            } else if needsInitialPosition || previous == nil || previous?.position != snapshot.position
                || previous?.phase != .idle
            {
                needsInitialPosition = true
                if let offset = centeredOffset(at: snapshot.position) {
                    scroll(to: offset)
                    needsInitialPosition = false
                }
            }
            scrollSegment = nil
            return
        }

        guard let destinationID = snapshot.destinationID,
            let destinationIndex = spaceIDs.firstIndex(of: destinationID),
            let clipView, let destinationOffset = centeredOffset(at: CGFloat(destinationIndex))
        else { return }
        if scrollSegment?.generation != snapshot.generation || scrollSegment?.phase != snapshot.phase
            || scrollSegment?.destinationID != destinationID
        {
            // Capture the real lane offset on interruption, release or reversal.
            // Manual overflow scrolling therefore cannot jump at gesture start.
            scrollSegment = SpacePickerScrollProgress(
                generation: snapshot.generation, phase: snapshot.phase, destinationID: destinationID,
                startPosition: previous.flatMap { $0.generation == snapshot.generation ? $0.position : nil }
                    ?? snapshot.position,
                destinationPosition: CGFloat(destinationIndex),
                startOffset: clipView.bounds.minX, destinationOffset: destinationOffset)
        }
        if let transition = snapshot.transition {
            let positions = transition.positions.map { published.place($0, among: spaceIDs) }
            if animateHighlight(transition, through: positions) { activeTransition = transition }
            if let scrollSegment, let layer = clipView.layer {
                let start = NSValue(point: CGPoint(x: scrollSegment.startOffset, y: clipView.bounds.minY))
                let end = NSValue(point: CGPoint(x: scrollSegment.destinationOffset, y: clipView.bounds.minY))
                scroll(to: scrollSegment.destinationOffset)
                transition.animate(
                    layer, keyPath: "bounds.origin", values: [start, end], followsSpaceBoundaries: false)
            }
        } else if let scrollSegment {
            advanceScroll(scrollSegment, position: snapshot.position)
        }
    }

    /// Moves the selection along `transition`, through the icons at
    /// `positions`, one for each of the transition's own.
    private func animateHighlight(_ transition: SpacePagerSettlement, through positions: [CGFloat]) -> Bool {
        let frames = positions.compactMap { selectionFrame(at: $0) }
        let colors = positions.compactMap { interpolated(self.colors, at: $0) }
        guard frames.count == positions.count, colors.count == frames.count else { return false }
        animateOutline(transition, through: positions)
        transition.animate(
            highlight, keyPath: "position", values: frames.map { NSValue(point: CGPoint(x: $0.midX, y: $0.midY)) })
        transition.animate(highlight, keyPath: "bounds.size", values: frames.map { NSValue(size: $0.size) })
        let insets = positions.map { selectionInset(at: $0) }
        transition.animate(
            highlight, keyPath: "path", values: zip(frames, insets).map { selectionPath(in: $0.size, inset: $1) })
        transition.animate(highlight, keyPath: "fillColor", values: colors.map(\.cgColor))
        return true
    }

    /// Moves the group highlight on the selection's clock: it grows into a
    /// group, holds within one and shrinks back as the selection leaves.
    private func animateOutline(_ transition: SpacePagerSettlement, through positions: [CGFloat]) {
        let outlines = positions.map { outlineFrame(at: $0) }
        let colors = positions.compactMap { outlineColor(groupColors, at: $0) }
        guard outlines.allSatisfy({ $0 != nil }), colors.count == outlines.count else {
            groupOutline.isHidden = true
            return
        }
        let frames = outlines.compactMap { $0 }
        groupOutline.isHidden = false
        transition.animate(
            groupOutline, keyPath: "position",
            values: frames.map { NSValue(point: CGPoint(x: $0.rect.midX, y: $0.rect.midY)) })
        transition.animate(groupOutline, keyPath: "bounds.size", values: frames.map { NSValue(size: $0.rect.size) })
        transition.animate(groupOutline, keyPath: "opacity", values: frames.map { Float($0.opacity) })
        transition.animate(groupOutline, keyPath: "path", values: frames.map { outlinePath(in: $0.rect.size) })
        transition.animate(groupOutline, keyPath: "fillColor", values: colors.map(\.cgColor))
    }

    private func advanceScroll(_ segment: SpacePickerScrollProgress, position: CGFloat) {
        scroll(to: segment.offset(at: position))
    }

    private func centeredOffset(at position: CGFloat) -> CGFloat? {
        guard let clipView, let document = clipView.documentView,
            let frame = interpolatedFrame(at: position)
        else { return nil }
        let center = document.convert(CGPoint(x: frame.midX, y: frame.midY), from: self)
        let minimum = document.bounds.minX
        let maximum = max(minimum, document.bounds.maxX - clipView.bounds.width)
        return min(maximum, max(minimum, center.x - clipView.bounds.width / 2))
    }

    private func scroll(to offset: CGFloat) {
        guard let clipView, abs(clipView.bounds.minX - offset) > 0.001 else { return }
        clipView.scroll(to: CGPoint(x: offset, y: clipView.bounds.minY))
        clipView.enclosingScrollView?.reflectScrolledClipView(clipView)
    }

    private func drawHighlight(at position: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let frame = selectionFrame(at: position), let color = interpolated(colors, at: position) else {
            highlight.isHidden = true
            groupOutline.isHidden = true
            return
        }
        drawOutline(at: position)
        highlight.isHidden = false
        highlight.frame = frame
        highlight.path = selectionPath(in: frame.size, inset: selectionInset(at: position))
        highlight.fillColor = color.cgColor
        highlight.strokeColor = nil
        highlight.lineWidth = 0
    }

    /// Draws the group highlight at `position`, or hides it where it wraps
    /// nothing.
    private func drawOutline(at position: CGFloat) {
        guard let outline = outlineFrame(at: position), let color = outlineColor(groupColors, at: position) else {
            groupOutline.isHidden = true
            return
        }
        groupOutline.isHidden = false
        groupOutline.frame = outline.rect
        groupOutline.opacity = Float(outline.opacity)
        groupOutline.path = outlinePath(in: outline.rect.size)
        groupOutline.fillColor = color.cgColor
        groupOutline.strokeColor = nil
        groupOutline.lineWidth = 0
    }

    /// The selection's path in a frame `size` set `inset` inside a group's
    /// outline: the outline's shape drawn that far in, so the two keep
    /// concentric corners.
    private func selectionPath(in size: CGSize, inset: CGFloat) -> CGPath {
        CrestSpaceIconPickerShape(style: style)
            .inset(by: inset)
            .path(in: CGRect(origin: .zero, size: size).insetBy(dx: -inset, dy: -inset))
            .cgPath
    }

    private func outlinePath(in size: CGSize) -> CGPath {
        CrestSpaceIconPickerShape(style: style)
            .path(in: CGRect(origin: .zero, size: size))
            .cgPath
    }

    private func outlineFrame(at position: CGFloat) -> SpacePickerGroupOutline.Frame? {
        outline.frame(
            at: position, frames: { [frames, spaceIDs] in frames[spaceIDs[$0]] },
            inset: CrestSpaceIconPickerMetrics.groupSelectionInset)
    }

    /// The selection's frame at `position`: the segment, inset inside a
    /// group's outline.
    private func selectionFrame(at position: CGFloat) -> CGRect? {
        guard let frame = interpolatedFrame(at: position) else { return nil }
        let inset = selectionInset(at: position)
        return frame.insetBy(dx: inset, dy: inset)
    }

    /// How far the selection sits inside a group's outline at `position`.
    private func selectionInset(at position: CGFloat) -> CGFloat {
        outlineFrame(at: position)?.selectionInset ?? 0
    }

    private func interpolatedFrame(at position: CGFloat) -> CGRect? {
        guard let sample = SpacePagerInterpolation(position: position, count: spaceIDs.count),
            let start = frames[spaceIDs[sample.lower]], let end = frames[spaceIDs[sample.upper]],
            start.width > 0, start.height > 0, end.width > 0, end.height > 0
        else { return nil }
        return sample.frame(from: start, to: end)
    }

    /// The group outline's colour from `palette` at `position`: its
    /// primary's, so it stays one colour while the selection moves through
    /// the group.
    private func outlineColor(_ palette: [UUID: NSColor], at position: CGFloat) -> NSColor? {
        interpolated(palette, at: position) { outline.primary(of: $0) }
    }

    /// The colour from `palette` at `position`, blending the colours of the
    /// Spaces `index` picks for the positions either side of it.
    private func interpolated(
        _ palette: [UUID: NSColor], at position: CGFloat, of index: (Int) -> Int = { $0 }
    ) -> NSColor? {
        guard let sample = SpacePagerInterpolation(position: position, count: spaceIDs.count),
            let start = palette[spaceIDs[index(sample.lower)]]?.usingColorSpace(.deviceRGB),
            let end = palette[spaceIDs[index(sample.upper)]]?.usingColorSpace(.deviceRGB)
        else { return nil }
        let fraction = sample.fraction
        return NSColor(
            red: start.redComponent + (end.redComponent - start.redComponent) * fraction,
            green: start.greenComponent + (end.greenComponent - start.greenComponent) * fraction,
            blue: start.blueComponent + (end.blueComponent - start.blueComponent) * fraction,
            alpha: start.alphaComponent + (end.alphaComponent - start.alphaComponent) * fraction)
    }

    func disconnect() {
        presentation?.removeObserver(owner: self)
        isObserving = false
        clipView?.layer?.removeAnimation(forKey: "spaceTransition.bounds.origin")
        follow(nil)
        scrollSegment = nil
        activeTransition = nil
        highlight.removeAllAnimations()
        groupOutline.removeAllAnimations()
        lastViewportWidth = 0
        lastContentWidth = 0
        needsInitialPosition = true
    }
}

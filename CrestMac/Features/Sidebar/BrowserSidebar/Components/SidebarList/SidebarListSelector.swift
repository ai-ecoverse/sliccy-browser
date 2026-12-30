import AppKit
import QuartzCore
import SwiftUI

/// The selection while it moves between the native sidebar list's rows, or
/// stands at the list's edge as the pill. The moving surface clips the
/// selected appearance of each row to the part it covers. The rows stay
/// in place unless a scroll gathers the selected row into the pill.
/// Only a glide to or from a pinned tile crosses the header, above the
/// pin backgrounds and below their icons. Where a customized layout stands
/// the tiles outside the list's side, the glide rises over the whole window
/// and draws the tiles' icons over itself where it passes them.
///
/// Core Animation moves it and changes its shape. The surface and the rows it
/// carries are drawn once, at sizes that do not change, and the surface's
/// own layer clips them to the shape it has, so SwiftUI lays nothing out
/// while the selection moves or the list scrolls. All of it plays relative to
/// where the surface rests, so a list that scrolls under a move only shifts
/// that place, and the move plays on.
@MainActor
final class SidebarListSelector: NSView {
    // MARK: - Types

    private class Part: NSView {
        override var isFlipped: Bool { true }
    }

    /// Where the selector stands while it rises over the window: the list's
    /// place there, laid out as the list is, taking no press of its own.
    private final class Rise: NSView {
        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            let hit = super.hitTest(point)
            return hit === self ? nil : hit
        }
    }

    /// What the selection is made of over a tab: the surface under what it
    /// carries, and what that wears.
    struct Surface {
        let ground: SidebarListHostedView<SidebarListSelectorGround>
        let style: SidebarListSelectorStyle
    }

    /// A row the selection carries, as it looks in its place in the list.
    struct Cargo {
        let tabID: UUID
        let picture: SidebarListHostedView<SidebarListSelectorRow>
        let size: CGSize
        /// How far the row's favicon begins past its surface's leading edge.
        let lead: CGFloat
        /// Where the selection lies for the row.
        let place: SidebarListSelectorPose
    }

    /// The icons of pinned tiles that stand outside the list's side, which the
    /// selection draws over its surface where it passes them while it rises
    /// over the window, so it lies under them as under the sidebar's own.
    struct TileIcons {
        let picture: SidebarListHostedView<SidebarListSelectorTileIcons>
        /// Where the tiles lie together, in the list's place.
        let room: CGRect
    }

    /// One of the two views that draw what the selection carries, which
    /// take turns as it goes from one row to another.
    @MainActor
    private final class Carrier {
        /// As large as any row, and masked to what shows of this one.
        let view = Part()
        let mask = CAGradientLayer()
        var host: NSHostingView<SidebarListHostedView<SidebarListSelectorRow>>?
        var tabID: UUID?
        var size = CGSize.zero
        var lead: CGFloat = 0
        var place: SidebarListSelectorPose?

        init() {
            view.wantsLayer = true
            mask.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
            view.layer?.mask = mask
        }
    }

    /// The selection's surface, clipped to its current shape.
    private final class Sheet: Part {
        // MARK: - Variables

        private let backing = Part()
        private var hosts: [Int: NSHostingView<SidebarListHostedView<SidebarListSelectorGround>>] = [:]

        // MARK: - Initializers

        override init(frame: NSRect) {
            super.init(frame: frame)
            for part in [self, backing] { part.wantsLayer = true }
            clipsToBounds = true
            layer?.cornerCurve = .continuous
            addSubview(backing)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        // MARK: - Actions - Drawing

        /// Draws `surface` as the one at `index` among those the selection
        /// goes between.
        func draw(_ surface: Surface, at index: Int) {
            if let host = hosts[index] {
                host.rootView = surface.ground
                return
            }
            let host = SidebarListSelector.host(surface.ground)
            host.frame = backing.bounds
            // Opacity accounts for the surfaces below each one in this order.
            host.layer?.zPosition = CGFloat(index)
            backing.addSubview(host)
            hosts[index] = host
        }

        /// Each layer covers part of the stack below it. Divide its share by
        /// the share left after the layers above, so the fill mixes at the
        /// same pace as the edge and glow, in either direction.
        private static func opacity(of index: Int, in shares: [CGFloat]) -> Float {
            guard shares[index] > 0 else { return 0 }
            return Float(shares[index] / shares[...index].reduce(0, +))
        }

        /// Shows each surface by its share, with the edge of `style`.
        func wear(_ shares: [CGFloat], _ style: SidebarListSelectorStyle?) {
            for (index, host) in hosts {
                host.layer?.opacity = Self.opacity(of: index, in: shares)
            }
            guard let style else { return }
            layer?.borderColor = style.edge.cgColor
            layer?.borderWidth = style.edge.opacity > 0 ? style.edgeWidth : 0
        }

        func lay(at pose: SidebarListSelectorPose, ground: CGRect) {
            frame = pose.frame
            layer?.cornerRadius = pose.cornerRadius
            if backing.frame != ground { backing.frame = ground }
            for host in hosts.values where host.frame != backing.bounds { host.frame = backing.bounds }
        }

        // MARK: - Actions - Moving

        /// Plays `reel` up to `rest`, where the sheet lies, between surfaces
        /// as `blend` has them.
        func play(_ reel: Reel, to rest: SidebarListSelectorPose, _ blend: Blend?) {
            guard let parent = superview else { return }
            let poses = reel.poses
            reel.glide(layer, in: parent, to: rest.frame.origin, key: SidebarListSelector.travelKey) {
                poses[$0].frame.origin
            }
            if reel.changesShape(from: rest) {
                reel.add("bounds.size.width", to: layer, isAdditive: true) {
                    NSNumber(value: Double(poses[$0].frame.width - rest.frame.width))
                }
                reel.add("bounds.size.height", to: layer, isAdditive: true) {
                    NSNumber(value: Double(poses[$0].frame.height - rest.frame.height))
                }
                reel.add("cornerRadius", to: layer) { NSNumber(value: Double(poses[$0].cornerRadius)) }
            }
            guard let blend else { return }
            for (index, host) in hosts {
                reel.add("opacity", to: host.layer) {
                    NSNumber(value: Self.opacity(of: index, in: blend.shares[$0]))
                }
            }
            guard let styles = blend.styles else { return }
            reel.add("borderColor", to: layer) { styles[$0].edge.cgColor }
            reel.add("borderWidth", to: layer) { NSNumber(value: Double(styles[$0].edgeWidth)) }
        }

        func stopPlaying() {
            layer?.removeAllAnimations()
            for host in hosts.values { host.layer?.removeAllAnimations() }
        }
    }

    /// How much of the selection each surface is at each frame of a move, and
    /// what it wears then, or nil before every surface is drawn.
    private struct Blend {
        let shares: [[CGFloat]]
        let styles: [SidebarListSelectorStyle]?
    }

    /// A move as Core Animation plays it: a sample for each frame.
    @MainActor
    private struct Reel {
        // MARK: - Variables

        let times: [TimeInterval]
        let poses: [SidebarListSelectorPose]
        let duration: TimeInterval
        let step: TimeInterval
        /// When on the media clock the move shows its first sample, or nil
        /// for the frame that first shows it.
        let begin: CFTimeInterval?

        // MARK: - Initializers

        /// `motion` from `start` on its clock, for as long as `duration`,
        /// shown from `begin` on the media clock.
        init(
            _ motion: SidebarListSelectorMotion, from start: TimeInterval, lasting duration: TimeInterval,
            step: TimeInterval, begin: CFTimeInterval?
        ) {
            let count = max(1, Int((duration / step).rounded(.up)))
            times = (0...count).map { start + min(duration, Double($0) * step) }
            poses = times.map { motion.pose(at: $0) }
            self.duration = duration
            self.step = step
            self.begin = begin
        }

        // MARK: - Actions - Playing

        func changesShape(from rest: SidebarListSelectorPose) -> Bool {
            poses.contains { $0.frame.size != rest.frame.size || $0.cornerRadius != rest.cornerRadius }
        }

        func add(
            _ keyPath: String, to layer: CALayer?, key: String? = nil, isAdditive: Bool = false,
            value: (_ index: Int) -> Any
        ) {
            guard let layer else { return }
            let animation = BrowserStagePiece.motion(keyPath, on: layer, lasting: duration, step: step) { time in
                value(min(poses.count - 1, Int((time / step - 0.001).rounded(.up))))
            }
            if let begin { animation.beginTime = layer.convertTime(begin, from: nil) }
            animation.isAdditive = isAdditive
            layer.add(animation, forKey: key ?? keyPath)
        }

        /// Moves `layer`, which lies at `end` in `parent`, through each `point`.
        func glide(
            _ layer: CALayer?, in parent: NSView, to end: CGPoint, key: String = "position",
            at point: (_ index: Int) -> CGPoint
        ) {
            let direction = SidebarListSelector.direction(in: parent)
            add("position", to: layer, key: key, isAdditive: true) { index in
                let shown = point(index)
                return NSValue(point: CGPoint(x: shown.x - end.x, y: (shown.y - end.y) * direction))
            }
        }
    }

    // MARK: - Static Variables

    /// The surface's travel, by which the selector tells how far its motion
    /// has run.
    fileprivate static let travelKey = "sidebar-list-selection-travel"
    /// How far the drawn surface stands out past the list, so its own edges
    /// never show.
    private static let groundOutset: CGFloat = 24

    // MARK: - Variables

    /// The list under the selector, which scrolling over the pill moves.
    weak var scrollView: NSScrollView?
    /// Whether a move to or from a pinned tile rises over the window, as the
    /// tiles stand outside the list's side, past its edges and the page's.
    var risesToTiles = false
    /// The list the selector belongs to, while it stands over the window.
    private weak var home: NSView?
    private let rise = Rise()
    /// Told when the selection comes to rest after a move.
    var didArrive: (() -> Void)?

    /// What the surface casts round it. It travels with the surface, and is as
    /// large as the list whatever the surface's size.
    private let halo = Part()
    private let shadowLayer = CALayer()
    private let shadowMask = CAShapeLayer()
    private let glowLayer = CALayer()
    private let glowMask = CAShapeLayer()
    private let body = Sheet(frame: .zero)
    /// The ordinary highlight and two pin colors that take turns blending.
    private var surfaces: [Surface?] = [nil, nil, nil]
    /// Which of `surfaces` the selection lies on where it comes to rest.
    private var ground = 0
    private var press: NSHostingView<SidebarListHostedView<SidebarListSelectorPress>>?

    private var carriers = [Carrier(), Carrier()]
    /// Draws the icons of tiles outside the list's side, where they lie,
    /// while the selection rises over the window.
    private let iconLayer = Part()
    private var iconHost: NSHostingView<SidebarListHostedView<SidebarListSelectorTileIcons>>?
    /// Where the icons the selection draws lie, in the list's place.
    private var iconRoom: CGRect?
    /// While switching tabs, keep both rows in place under the moving clip.
    private(set) var holdsContent = false
    /// A glide interrupted on its way to or from a pin can still be above the list.
    private var crossesHeader = false
    private var pill = SidebarListSelectorPose.Pill(iconSize: TabFaviconMetrics.defaultSize)
    private var isRightToLeft = false

    /// The selection's motion, on a clock of its own that runs only while
    /// the motion plays, or nil while the selector is away.
    private var motion: SidebarListSelectorMotion?
    /// When on that clock the motion that plays began, and ends.
    private var playing: (start: TimeInterval, end: TimeInterval) = (0, 0)
    private var generation = 0
    /// Whether the selector shows: one that waits for the row to give the
    /// selection up, or that has given it back, is laid out unseen.
    private var isShown = false

    /// The room a surface has to show any shape of the selection in.
    private var room: CGRect {
        // Either end of a move may be the taller, as a pinned tile is.
        let heights = carriers.map(\.size.height) + [resting?.frame.height ?? 0]
        return CGRect(x: 0, y: 0, width: bounds.width, height: (heights.max() ?? 0) * 2)
    }
    /// Whether the pill takes presses.
    var takesPresses = true

    override var isFlipped: Bool { true }

    /// Whether the selector holds the selection, rather than a row.
    var isOut: Bool { motion != nil }
    var isMoving: Bool { motion?.settlesAt.map { $0 > time } ?? false }
    /// Where the selection is going, or stands.
    var resting: SidebarListSelectorPose? { motion?.resting }

    /// How much of the selection each of `surfaces` is where it rests.
    private var restingShares: [CGFloat] {
        motion?.shares(at: .infinity) ?? surfaces.indices.map { $0 == ground ? 1 : 0 }
    }

    private var isPressable: Bool {
        isShown && takesPresses && (resting?.collapse ?? 0) >= SidebarListSelectorPose.pressableCollapse
    }

    /// The time on the motion's clock.
    var time: TimeInterval { time(at: CACurrentMediaTime()).clock }

    private var frameStep: TimeInterval { BrowserStagePiece.frameStep(on: window?.screen) }

    // MARK: - Initializers

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clipsToBounds = true
        isHidden = true
        halo.wantsLayer = true
        addSubview(halo)
        for layer in [shadowLayer, glowLayer] { halo.layer?.addSublayer(layer) }
        for mask in [shadowMask, glowMask] { mask.fillRule = .evenOdd }
        shadowLayer.mask = shadowMask
        glowLayer.mask = glowMask
        addSubview(body)
        for carrier in carriers { body.addSubview(carrier.view) }
        iconLayer.wantsLayer = true
        iconLayer.isHidden = true
        body.addSubview(iconLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Input

    /// Only the pill takes presses. Over a row, the row answers, as it does
    /// while it draws the selection itself.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isPressable, let press, let hit = super.hitTest(point), hit.isDescendant(of: press) else { return nil }
        return hit
    }

    override func scrollWheel(with event: NSEvent) {
        guard let scrollView else { return super.scrollWheel(with: event) }
        scrollView.scrollWheel(with: event)
    }

    override func accessibilityChildren() -> [Any]? {
        isPressable ? press.map { [$0] } ?? [] : []
    }

    // MARK: - Actions - Drawing

    /// Draws the selection's surface over the list's rows and what it wears.
    func draw(_ surface: Surface, pill: SidebarListSelectorPose.Pill) {
        let style = surface.style
        isRightToLeft = surface.ground.environment.layoutDirection == .rightToLeft
        self.pill = pill
        draw(surface, at: 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (layer, worn) in [(shadowLayer, style.shadow), (glowLayer, style.glow)] {
            layer.isHidden = worn == nil
            guard let worn else { continue }
            layer.shadowColor = worn.color.cgColor
            layer.shadowOpacity = 1
            layer.shadowRadius = worn.radius
            layer.shadowOffset = CGSize(width: 0, height: worn.yOffset * Self.direction(in: halo))
        }
        wear(restingShares)
        CATransaction.commit()
    }

    private func draw(_ surface: Surface, at index: Int) {
        surfaces[index] = surface
        body.draw(surface, at: index)
    }

    /// A departure starts in the pin's color. On the way to another pin
    /// the highlight travels in its ordinary color until tintPin takes over.
    func stand(on tile: Surface) {
        if ground == 0 { ground = 1 }
        guard motion == nil else { return }
        draw(tile, at: ground)
    }

    /// Shows each of `surfaces`, and wears its edge and glow, by its share.
    private func wear(_ shares: [CGFloat]) {
        let style = self.style(at: shares)
        body.wear(shares, style)
        if let glow = style?.glow { glowLayer.shadowColor = glow.color.cgColor }
    }

    /// What the selection wears while each of `surfaces` is as much of it as
    /// its share, or nil before any is drawn.
    private func style(at shares: [CGFloat]) -> SidebarListSelectorStyle? {
        let worn = zip(surfaces, shares).compactMap { surface, share in
            share > 0 ? surface.map { (style: $0.style, share: share) } : nil
        }
        return worn.count > 1 ? SidebarListSelectorStyle(blending: worn) : worn.first?.style
    }

    /// Draws what the pill answers: its arrow, toward the row past an edge.
    func draw(press view: SidebarListHostedView<SidebarListSelectorPress>) {
        if let press {
            press.rootView = view
        } else {
            let host = Self.host(view)
            body.addSubview(host)
            press = host
        }
    }

    /// Keep the departing row and the destination in their own places so
    /// each can show its selected appearance where the surface passes.
    func carry(_ row: Cargo) {
        if let previous = carriers[0].tabID, previous != row.tabID { carriers.swapAt(0, 1) }
        let carrier = carriers[0]
        carrier.tabID = row.tabID
        fit(row.size, lead: row.lead, at: row.place)
        if let host = carrier.host {
            host.rootView = row.picture
        } else {
            let host = Self.host(row.picture)
            carrier.view.addSubview(host)
            carrier.host = host
        }
        ground = 0
    }

    /// Draws `icons` over the surface where it passes them as it rises over
    /// the window, or none.
    func carry(tileIcons icons: TileIcons?) {
        iconRoom = icons?.room
        guard let icons else {
            iconHost?.rootView = SidebarListHostedView(
                content: SidebarListSelectorTileIcons(tiles: [], context: nil), environment: EnvironmentValues())
            return
        }
        if let iconHost {
            iconHost.rootView = icons.picture
        } else {
            let host = Self.host(icons.picture)
            iconLayer.addSubview(host)
            iconHost = host
        }
    }

    /// Draws the carried row at `size`, its favicon `lead` in, as the list
    /// gives its place.
    func fit(_ size: CGSize, lead: CGFloat, at place: SidebarListSelectorPose) {
        carriers[0].size = size
        carriers[0].lead = lead
        carriers[0].place = place
    }

    /// Takes the carried row's place to be `place`, as the list moves it.
    func seatContent(at place: SidebarListSelectorPose) {
        carriers[0].place = place
    }

    /// Leaves what the selection carries in its row from its next move on,
    /// until it comes to rest.
    func holdContent(crossesHeader: Bool = false) {
        holdsContent = true
        self.crossesHeader = self.crossesHeader || crossesHeader
    }

    /// Carries its row again, at rest on it, or nothing on a pinned tile.
    private func settleContent() {
        holdsContent = false
        crossesHeader = false
        dropContent(keepingCurrent: ground == 0)
    }

    private func dropContent(keepingCurrent: Bool = false) {
        for carrier in carriers.dropFirst(keepingCurrent ? 1 : 0) {
            carrier.tabID = nil
            carrier.place = nil
        }
    }

    fileprivate static func host<Content: View>(_ view: Content) -> NSHostingView<Content> {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.wantsLayer = true
        return host
    }

    // MARK: - Actions - Moving

    /// Stands the selection at `pose` at once.
    func place(at pose: SidebarListSelectorPose) {
        motion = SidebarListSelectorMotion(at: pose, on: ground, of: surfaces.count)
        playing = (0, 0)
        render()
    }

    /// Sends the selection to `pose` from where it shows, keeping its speed.
    func move(to pose: SidebarListSelectorPose) {
        guard motion != nil else { return place(at: pose) }
        motion?.move(to: pose, at: time, along: CrestMotion.selectionGlideSpring)
        render()
    }

    /// Blend into the current pin color before handing the selection back to the tile.
    /// The page may have changed its color during the glide or the blend itself.
    func tintPin(_ tile: Surface) {
        guard let motion, ground != 0 else { return }
        if restingShares[ground] == 1, surfaces[ground]?.style == tile.style { return }
        // Leave both colors intact while they are visible. At the end of the
        // blend, land(at:) reads the pin's latest accent and tries again.
        let now = time
        // At completion the layers already show their exact resting values.
        let shares = motion.shares(at: now < playing.end ? now : .infinity)
        let pins = surfaces.indices.dropFirst()
        guard let free = pins.first(where: { shares[$0] == 0 }) else { return }
        ground = pins.first(where: { surfaces[$0]?.style == tile.style }) ?? free
        draw(tile, at: ground)
        self.motion?.blend(to: ground, at: now, along: CrestMotion.selectionGlideSpring)
        render()
    }

    /// Moves the selection, and where it is headed, by `distance` down, with
    /// the rows under it. What plays goes on undisturbed, as it is relative
    /// to where the surface rests.
    func shift(by distance: CGFloat) {
        motion?.shift(by: distance)
        guard let rest = resting else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for part in [halo, body] { part.setFrameOrigin(rest.frame.origin) }
        if let iconRoom { iconLayer.setFrameOrigin(iconOrigin(of: iconRoom, in: rest)) }
        scrollContent(by: distance)
        CATransaction.commit()
    }

    /// Moves what stays in the list's rows by `distance` down, as those scroll
    /// under a selection on its way. The pill scrolls with none of them.
    func scrollContent(by distance: CGFloat) {
        guard holdsContent, let rest = resting else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for carrier in carriers {
            if carrier.place?.collapse == 0 { carrier.place?.frame.origin.y += distance }
            carrier.view.setFrameOrigin(contentOrigin(of: carrier, in: rest))
        }
        CATransaction.commit()
    }

    /// Shows the selection where it is.
    func reveal() {
        guard motion != nil, !isShown else { return }
        isShown = true
        setOpacity(1)
    }

    /// Lets the selection go to a row, or away, at once on screen. The view
    /// hides in the next turn, as this one may be in the middle of drawing
    /// the row that takes the selection.
    func withdraw() {
        guard motion != nil else { return }
        motion = nil
        isShown = false
        holdsContent = false
        crossesHeader = false
        generation += 1
        setOpacity(0)
        dropContent()
        DispatchQueue.main.async { [weak self] in
            guard let self, motion == nil else { return }
            stopPlaying()
            ground = 0
            isHidden = true
            stand(overWindow: false)
        }
    }

    /// Stands the selector over the window, above the page and every side,
    /// in the list's place there, or back in its list. Only what a move
    /// plays from where it shows goes on across the change.
    private func stand(overWindow: Bool) {
        iconLayer.isHidden = !overWindow || iconRoom == nil
        guard overWindow else {
            guard superview === rise else { return }
            if let home {
                home.addSubview(self)
                frame = home.bounds
            } else {
                removeFromSuperview()
            }
            rise.removeFromSuperview()
            self.home = nil
            return
        }
        guard let home = home ?? superview,
            let lift = sequence(first: home, next: \.superview).lazy
                .compactMap({ ($0 as? BrowserSelectionLifting)?.selectionLift }).first
        else { return }
        self.home = home
        if rise.superview !== lift {
            rise.wantsLayer = true
            lift.addSubview(rise)
        }
        rise.frame = home.convert(home.bounds, to: lift)
        if superview !== rise { rise.addSubview(self) }
        frame = rise.bounds
    }

    /// Shows the selector at `opacity` from the frame being drawn, whatever
    /// animation the update it happens in runs with.
    private func setOpacity(_ opacity: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.removeAnimation(forKey: "opacity")
        layer?.opacity = Float(opacity)
        CATransaction.commit()
    }

    private func stopPlaying() {
        body.stopPlaying()
        for layer in [layer, halo.layer, shadowLayer, shadowMask, glowLayer, glowMask, press?.layer] {
            layer?.removeAllAnimations()
        }
        for carrier in carriers {
            for layer in [carrier.view.layer, carrier.mask, carrier.host?.layer] { layer?.removeAllAnimations() }
        }
        iconLayer.layer?.removeAllAnimations()
    }

    /// The time on the motion's clock at `now` on the media clock, and
    /// whether the motion shows then, part of the way along.
    private func time(at now: CFTimeInterval) -> (clock: TimeInterval, isShowing: Bool) {
        guard let elapsed = BrowserStagePiece.elapsed(Self.travelKey, on: body.layer, at: now) else {
            return (playing.end, false)
        }
        let clock = min(playing.end, playing.start + elapsed)
        return (clock, elapsed > 0 && clock < playing.end)
    }

    /// Lays the selection where its motion settles, and plays the way there
    /// from where it shows now.
    private func render() {
        guard let motion else { return }
        let now = CACurrentMediaTime()
        let (start, isShowing) = time(at: now)
        let end = max(start, motion.settlesAt ?? start)
        let plays = end > start && window != nil
        if !plays { settleContent() }
        // A move that takes over one on screen goes on from where that one
        // shows, however long the main thread holds the commit that brings
        // it. A first one waits for the frame that shows it.
        let reel = Reel(motion, from: start, lasting: end - start, step: frameStep, begin: isShowing ? now : nil)
        generation += 1
        let current = generation
        isHidden = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stopPlaying()
        // The list's edges cut the selection off over its rows. On its way to
        // a pinned tile and back it shows over the header between them.
        let reachesTile = ground != 0 || crossesHeader || motion.changesSurface
        stand(overWindow: reachesTile && risesToTiles)
        if reachesTile || !clipsToBounds { wear(restingShares) }
        clipsToBounds = !reachesTile || (motion.resting.collapse == 1 && motion.resting.frame.maxY <= 0)
        lay(at: motion.resting)
        CATransaction.commit()
        playing = (start, end)
        guard plays else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == current else { return }
                self.arrive()
            }
        }
        play(motion, reel)
        CATransaction.commit()
    }

    private func arrive() {
        clipsToBounds = ground == 0
        if ground == 0 { stand(overWindow: false) }
        if holdsContent, let motion {
            settleContent()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            lay(at: motion.resting)
            CATransaction.commit()
        }
        didArrive?()
    }

    /// Lays every part out as `pose` shows it.
    private func lay(at pose: SidebarListSelectorPose) {
        layer?.opacity = isShown ? 1 : 0
        let room = self.room
        let groundFrame = room.insetBy(dx: -Self.groundOutset, dy: -Self.groundOutset)
        body.lay(at: pose, ground: groundFrame)
        for carrier in carriers {
            let shown = contentPose(of: carrier, in: pose)
            carrier.view.frame = CGRect(origin: contentOrigin(of: carrier, in: pose), size: room.size)
            layMask(of: carrier, at: shown)
            guard let host = carrier.host else { continue }
            host.frame = CGRect(origin: origin(of: carrier, in: shown), size: carrier.size)
            host.layer?.opacity = carrier.tabID == nil ? 0 : 1
        }
        if let iconRoom {
            iconLayer.frame = CGRect(origin: iconOrigin(of: iconRoom, in: pose), size: iconRoom.size)
            iconHost?.frame = iconLayer.bounds
        }
        press?.frame = CGRect(origin: pressOrigin(in: pose), size: pill.size)
        press?.layer?.opacity = pressOpacity(in: pose)
        halo.frame = CGRect(origin: pose.frame.origin, size: bounds.size)
        let haloBounds = halo.layer?.bounds ?? .zero
        for layer in [shadowLayer, shadowMask, glowLayer, glowMask] { layer.frame = haloBounds }
        shadowLayer.shadowPath = haloPath(around: pose)
        glowLayer.shadowPath = shadowLayer.shadowPath
        shadowMask.path = haloMaskPath(around: pose)
        glowMask.path = shadowMask.path
    }

    /// Plays `motion` as `reel` samples it.
    private func play(_ motion: SidebarListSelectorMotion, _ reel: Reel) {
        let poses = reel.poses
        let rest = motion.resting
        let blend = motion.changesSurface ? self.blend(of: motion, along: reel) : nil
        body.play(reel, to: rest, blend)
        reel.glide(halo.layer, in: self, to: rest.frame.origin) { poses[$0].frame.origin }
        let hasGlow = surfaces[0]?.style.glow != nil
        if reel.changesShape(from: rest) {
            if surfaces[0]?.style.shadow != nil {
                reel.add("shadowPath", to: shadowLayer) { haloPath(around: poses[$0]) }
                reel.add("path", to: shadowMask) { haloMaskPath(around: poses[$0]) }
            }
            if hasGlow {
                reel.add("shadowPath", to: glowLayer) { haloPath(around: poses[$0]) }
                reel.add("path", to: glowMask) { haloMaskPath(around: poses[$0]) }
            }
        }
        if hasGlow, let styles = blend?.styles {
            reel.add("shadowColor", to: glowLayer) { (styles[$0].glow?.color ?? styles[$0].edge).cgColor }
        }
        if let press {
            reel.glide(press.layer, in: body, to: pressOrigin(in: rest)) { pressOrigin(in: poses[$0]) }
            reel.add("opacity", to: press.layer) { NSNumber(value: pressOpacity(in: poses[$0])) }
        }
        if let iconRoom, !iconLayer.isHidden {
            // The icons stay where their tiles are, as the surface passes.
            reel.glide(iconLayer.layer, in: body, to: iconOrigin(of: iconRoom, in: rest)) {
                iconOrigin(of: iconRoom, in: poses[$0])
            }
        }
        guard !holdsContent else {
            // Against the surface's own way, so it stays where its row is.
            for carrier in carriers where carrier.tabID != nil {
                reel.glide(carrier.view.layer, in: body, to: contentOrigin(of: carrier, in: rest)) {
                    contentOrigin(of: carrier, in: poses[$0])
                }
            }
            return
        }
        // Only a scroll into or out of the pill moves a row with the surface.
        let carrier = carriers[0]
        guard let host = carrier.host else { return }
        reel.add("position.x", to: carrier.mask) { NSNumber(value: Double(contentMaskPosition(in: poses[$0]))) }
        reel.glide(host.layer, in: carrier.view, to: origin(of: carrier, in: rest)) {
            origin(of: carrier, in: poses[$0])
        }
    }

    /// How `motion` goes from one surface to another along `reel`.
    private func blend(of motion: SidebarListSelectorMotion, along reel: Reel) -> Blend {
        let shares = reel.times.map { motion.shares(at: $0) }
        let styles = shares.compactMap { style(at: $0) }
        return Blend(shares: shares, styles: styles.count == shares.count ? styles : nil)
    }

    // MARK: - Actions - Geometry

    /// Which way a layer's y runs in `view` against the view's own.
    fileprivate static func direction(in view: NSView) -> CGFloat {
        view.convertToLayer(NSPoint(x: 0, y: 1)).y - view.convertToLayer(.zero).y
    }

    /// Where something `width` wide that begins `lead` past the surface's
    /// leading edge lies in the surface.
    private func x(ofLead lead: CGFloat, width: CGFloat, in pose: SidebarListSelectorPose) -> CGFloat {
        isRightToLeft ? pose.frame.width - lead - width : lead
    }

    /// Where a carried row lies in the surface: its favicon where the
    /// surface's favicon is, and its middle at the surface's.
    private func origin(of carrier: Carrier, in pose: SidebarListSelectorPose) -> CGPoint {
        CGPoint(
            x: x(ofLead: pose.contentOffset(ofLead: carrier.lead), width: carrier.size.width, in: pose),
            y: (pose.frame.height - carrier.size.height) / 2)
    }

    /// The pose that lays out what `carrier` shows while the surface is at
    /// `pose`: its own place while it stays in its row.
    private func contentPose(of carrier: Carrier, in pose: SidebarListSelectorPose) -> SidebarListSelectorPose {
        holdsContent ? carrier.place ?? pose : pose
    }

    /// Where what `carrier` shows begins in the surface at `pose`.
    private func contentOrigin(of carrier: Carrier, in pose: SidebarListSelectorPose) -> CGPoint {
        let shown = contentPose(of: carrier, in: pose)
        return CGPoint(x: shown.frame.minX - pose.frame.minX, y: shown.frame.minY - pose.frame.minY)
    }

    /// Where icons lying in `room` begin in the surface at `pose`.
    private func iconOrigin(of room: CGRect, in pose: SidebarListSelectorPose) -> CGPoint {
        CGPoint(x: room.minX - pose.frame.minX, y: room.minY - pose.frame.minY)
    }

    /// The arrow stays with the pill's favicon, whether that travels or not.
    private func pressOrigin(in pose: SidebarListSelectorPose) -> CGPoint {
        let shown = contentPose(of: carriers[0], in: pose)
        let origin = contentOrigin(of: carriers[0], in: pose)
        return CGPoint(
            x: origin.x + x(ofLead: shown.lead - pill.inset, width: pill.size.width, in: shown),
            y: origin.y + (shown.frame.height - pill.size.height) / 2)
    }

    /// How much of the arrow shows where the pill's favicon is, whether that
    /// travels or not.
    private func pressOpacity(in pose: SidebarListSelectorPose) -> Float {
        Float(contentPose(of: carriers[0], in: pose).arrowOpacity)
    }

    /// Lays the mask that shows all of a row's content over the row, and
    /// only its favicon in the pill.
    private func layMask(of carrier: Carrier, at pose: SidebarListSelectorPose) {
        let mask = carrier.mask
        let size = carrier.view.bounds.size
        let fadeWidth = SidebarListSelectorPose.fadeWidth
        let width = size.width + fadeWidth * 2
        let solid = NSNumber(value: Double(1 - fadeWidth / max(width, 1)))
        mask.locations = [0, solid, 1]
        mask.startPoint = CGPoint(x: isRightToLeft ? 1 : 0, y: 0.5)
        mask.endPoint = CGPoint(x: isRightToLeft ? 0 : 1, y: 0.5)
        mask.anchorPoint = .zero
        mask.bounds = CGRect(x: 0, y: 0, width: width, height: size.height)
        mask.position = CGPoint(x: contentMaskPosition(in: pose), y: 0)
    }

    private func contentMaskPosition(in pose: SidebarListSelectorPose) -> CGFloat {
        // As wide as the room every carrier has.
        let width = bounds.width + SidebarListSelectorPose.fadeWidth * 2
        let end = pose.contentEnd(into: pill)
        return isRightToLeft ? pose.frame.width - end : end - width
    }

    /// The surface's outline in the halo, which begins where the surface does.
    private func haloPath(around pose: SidebarListSelectorPose) -> CGPath {
        let radius = min(pose.cornerRadius, pose.frame.width / 2, pose.frame.height / 2)
        // The continuous corners the surface has.
        return Path(
            roundedRect: halo.convertToLayer(CGRect(origin: .zero, size: pose.frame.size)), cornerRadius: radius,
            style: .continuous
        ).cgPath
    }

    /// All round the surface but not under it, where a shadow or a glow
    /// would show through the paper, which casts its own.
    private func haloMaskPath(around pose: SidebarListSelectorPose) -> CGPath {
        let path = CGMutablePath()
        let outset = BrowserTabSelectionGlow.outset
        path.addRect(
            halo.convertToLayer(CGRect(origin: .zero, size: pose.frame.size).insetBy(dx: -outset, dy: -outset)))
        path.addPath(haloPath(around: pose))
        return path
    }
}

/// A row the selection carries, at the corners and indent its place in the
/// list gives it.
struct SidebarListSelectorRow: View {
    // MARK: - Variables

    let lead: SidebarListLead
    let context: BrowserSidebarListContext

    var body: some View {
        BrowserSidebarTabRowPicture(tab: lead.tab, context: context, isSplitGroupMember: lead.isSplitMember)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.sidebarLayerDepth, lead.layerDepth)
            .environment(\.sidebarRowContentIndent, lead.contentIndent)
    }
}

/// The icons of pinned tiles outside the list's side, each where its tile
/// lies in the room they share, as the tiles draw them.
struct SidebarListSelectorTileIcons: View {
    // MARK: - Types

    struct Tile: Identifiable {
        let tab: TabStateModel
        /// Where the tile lies in the room.
        let frame: CGRect

        var id: UUID { tab.id }
    }

    // MARK: - Variables

    let tiles: [Tile]
    let context: BrowserSidebarListContext?

    var body: some View {
        let scale = BrowserSidebarDensity.current.contentScale
        ZStack(alignment: .topLeading) {
            if let context {
                ForEach(tiles) { tile in
                    TabStateFaviconView(
                        tab: tile.tab, favicons: context.favicons, profileID: context.space.profileID,
                        size: 19 * scale
                    )
                    .font(.system(size: 17 * scale, weight: .medium))
                    .browserTabResidency(isLoaded: tile.tab.nativeContent != nil || context.isLoaded(tile.tab.id))
                    .frame(width: tile.frame.width, height: tile.frame.height)
                    .offset(x: tile.frame.minX, y: tile.frame.minY)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

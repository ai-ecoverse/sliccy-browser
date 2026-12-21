import AppKit
import QuartzCore

/// Eases a mouse wheel's ticks over one sidebar list, as pages do for the same
/// wheel.
///
/// AppKit moves a list a discrete wheel's whole step in one frame. This takes
/// each tick that lands on the list, the same distance AppKit would move it,
/// and glides there over `CrestMotion.wheelScrollTransition`, quick to start
/// and gentle where it ends. A tick that comes while the list is still gliding
/// adds its distance to where the list is going and keeps the speed the list
/// has, so fast ticks run together into one continuous scroll.
///
/// Each tick scrolls the list once, to where the glide ends, and hands the way
/// there to Core Animation: the clip view's layer plays the glide as an
/// offset of the list that eases to nothing, at the display's full rate.
/// Nothing in the app runs on each frame of a glide, so SwiftUI lays the list
/// out once per tick rather than on every frame, and the glide is not held to
/// the frame rate macOS gives the app's own clock. The list hears how far
/// behind where it has scrolled a glide draws it, so the rows the glide
/// passes over stay ready.
///
/// Everything else stays AppKit's: trackpad gestures and their momentum, the
/// scroll bar, a sideways wheel, and every tick while Reduce Motion is on,
/// which keeps its direct steps. Any of them, or scrolling anywhere off the
/// list, ends a glide where it shows. So does a press on the list: AppKit and
/// the rows find what lies under the pointer from where the list has
/// scrolled, which the glide is still on its way to. Anything else that moves
/// the list ends a glide where that puts it.
@MainActor
final class BrowserSidebarWheelScroll {
    // MARK: - Types

    /// One glide, from where the list showed when the latest tick came to
    /// where the ticks so far take it, easing out over `duration`.
    ///
    /// Uses a monotonic cubic Hermite spline (`0 <= tangent / delta <= 3`) so
    /// ticks arriving mid-glide preserve the list's current velocity without
    /// overshooting or pulsing, while a glide starting from rest uses the full
    /// `3 * delta` ease-out cubic for immediate response.
    private struct Glide {
        let start: CGFloat
        let target: CGFloat
        /// Normalized starting slope (`initialVelocity * duration`), bounded to
        /// `3 * (target - start)` in the direction of travel for monotonicity.
        let initialTangent: CGFloat
        let startTime: CFTimeInterval
        let duration: CFTimeInterval

        /// When the glide comes to rest.
        var endTime: CFTimeInterval { startTime + duration }

        /// How much of the glide is done at `time`, from 0 to 1.
        func progress(at time: CFTimeInterval) -> CGFloat {
            CGFloat(min(max((time - startTime) / duration, 0), 1))
        }

        /// Where the list shows at `time`, as the clip view's origin, on the
        /// Hermite curve.
        func origin(at time: CFTimeInterval) -> CGFloat {
            let u = progress(at: time)
            let u2 = u * u
            let u3 = u2 * u
            let delta = target - start
            return start + delta * (3 * u2 - 2 * u3) + initialTangent * (u3 - 2 * u2 + u)
        }

        /// How fast the list moves at `time`, in points per second.
        func velocity(at time: CFTimeInterval) -> CGFloat {
            let u = progress(at: time)
            let delta = target - start
            let slope = delta * (6 * u - 6 * u * u) + initialTangent * (3 * u * u - 4 * u + 1)
            return slope / CGFloat(duration)
        }
    }

    // MARK: - Static Variables

    /// The clip view layer's animation that plays a glide.
    private static let animationKey = "crestWheelGlide"
    /// How many points of the curve the glide's keyframes take each second:
    /// twice a 120 Hz display's frames, so the render server's straight lines
    /// between them keep to the curve.
    private static let samplesPerSecond: CFTimeInterval = 240

    // MARK: - Variables

    /// Follows how far behind where the list has scrolled a glide draws it,
    /// in the content's coordinates, which run down the list: negative while
    /// it draws rows above, positive below, and zero once it lands. `scrolls`
    /// says the list scrolls next, for which the rows are best readied then,
    /// with both the trail and the scroll new.
    var onTrailChange: ((_ trail: CGFloat, _ scrolls: Bool) -> Void)?
    /// The trail the list last heard.
    private var trail: CGFloat = 0
    private weak var scrollView: NSScrollView?
    /// What stands over the list and hands it what scrolls there, so a wheel
    /// over it glides the list too.
    weak var overlay: NSView?
    private var monitor: Any?
    private var glide: Glide?
    /// Where the glide put the clip view, which is where the glide ends, so a
    /// move by anything else ends it.
    private var placedOrigin: CGFloat?
    /// Whether the clip view is moving because the glide moved it.
    private var isPlacing = false
    /// Ends the glide once its motion has played.
    private var settling: DispatchWorkItem?
    /// Watches the clip view for moves by anything else while a glide plays.
    private var boundsObserver: NSObjectProtocol?
    private weak var observedClipView: NSClipView?
    private var clipViewWasPostingBoundsChanges = false
    /// Cached hit-test location while a glide is active so rapid ticks at the
    /// same pointer position skip redundant full-window `hitTest` traversals.
    private var lastHitLocation: NSPoint?

    /// How far behind where it has scrolled a glide under way draws the list
    /// now, as `onTrailChange` counts it.
    var shownTrail: CGFloat {
        guard let glide else { return 0 }
        return glide.origin(at: CACurrentMediaTime()) - glide.target
    }

    isolated deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        settling?.cancel()
        stopWatchingBounds()
    }

    // MARK: - Actions - Attaching

    /// Eases the wheel over `scrollView` from now on, and no longer over the
    /// list it eased before.
    func attach(to scrollView: NSScrollView) {
        guard scrollView !== self.scrollView else { return }
        detach()
        self.scrollView = scrollView
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.scrollWheel, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            return handle(event)
        }
    }

    func detach() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let scrollView { removeMotion(from: scrollView) }
        stop()
        scrollView = nil
    }

    // MARK: - Actions - Wheel

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let scrollView else { return event }
        guard event.type == .scrollWheel else {
            // A press on the list lands on the row it shows under the pointer.
            if glide != nil, event.window === scrollView.window,
                scrollView.bounds.contains(scrollView.convert(event.locationInWindow, from: nil))
            {
                settle(in: scrollView)
                // The press's own work, such as showing the tab it selects,
                // can hold the window's next frame, while the glide's motion
                // plays on and the list would then jump back to where it
                // stopped. It stops on screen now.
                CATransaction.flush()
            }
            return event
        }
        let isWheelTick =
            !event.hasPreciseScrollingDeltas && event.phase.isEmpty && event.momentumPhase.isEmpty
            && abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX)
        guard isWheelTick || glide != nil else { return event }
        guard event.window === scrollView.window, lands(event, on: scrollView) else {
            // Scrolling somewhere else ends the glide where it shows.
            settle(in: scrollView)
            return event
        }
        guard isWheelTick, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            // Any other scrolling over the list takes it from where it shows.
            settle(in: scrollView)
            return event
        }
        return glide(byLines: event.scrollingDeltaY, in: scrollView, at: CACurrentMediaTime()) ? nil : event
    }

    /// Whether `event` lands on the list or its scroll bar itself, rather than
    /// on something above it or a scroll view inside it.
    private func lands(_ event: NSEvent, on scrollView: NSScrollView) -> Bool {
        guard !scrollView.isHiddenOrHasHiddenAncestor,
            scrollView.bounds.contains(scrollView.convert(event.locationInWindow, from: nil))
        else { return false }
        if glide != nil, let lastHitLocation,
            abs(lastHitLocation.x - event.locationInWindow.x) < 0.5,
            abs(lastHitLocation.y - event.locationInWindow.y) < 0.5
        {
            return true
        }
        guard let root = scrollView.window?.contentView?.superview ?? scrollView.window?.contentView,
            let hit = root.hitTest(event.locationInWindow)
        else { return false }
        let matched =
            hit === scrollView || hit.enclosingScrollView === scrollView
            || overlay.map { hit.isDescendant(of: $0) } == true
        lastHitLocation = matched ? event.locationInWindow : nil
        return matched
    }

    /// Glides the list as far as AppKit would move it for `lines` of the
    /// wheel, on from where a glide under way is going. Returns false when the
    /// list can't move that way and isn't gliding, which leaves the tick to
    /// AppKit.
    private func glide(byLines lines: CGFloat, in scrollView: NSScrollView, at time: CFTimeInterval) -> Bool {
        guard let documentView = scrollView.documentView else { return false }
        let clipView = scrollView.contentView
        let placed = clipView.bounds.origin.y
        if let placedOrigin, abs(placed - placedOrigin) > 0.5 {
            // Something else moved the list: the glide ends where that put it.
            removeMotion(from: scrollView)
            stop()
        }
        let wasIdle = glide == nil
        let distance = lines * scrollView.verticalLineScroll * (documentView.isFlipped ? -1 : 1)
        let landing = onPixels((glide?.target ?? placed) + distance, in: scrollView)
        let target = reachable(origin: landing, in: clipView)
        // Where the list shows now, which a glide under way still moves.
        let current = glide?.origin(at: time) ?? placed
        let remaining = target - current
        guard abs(remaining) > 0.5 else {
            // The tick leaves the list where it shows, such as one back the
            // other way that cancels what a glide had left: the glide ends
            // there.
            guard glide != nil else { return false }
            place(target, trailing: 0, in: scrollView)
            removeMotion(from: scrollView)
            stop()
            return true
        }

        // Preserve velocity across consecutive ticks in the same direction so
        // fast wheel bursts merge into one continuous glide without pulsing.
        var duration = CrestMotion.wheelScrollTransition
        let initialTangent: CGFloat
        if let velocity = glide?.velocity(at: time), velocity * remaining > 0 {
            let maxTangent = 3 * abs(remaining)
            if abs(velocity) * CGFloat(duration) > maxTangent {
                duration = TimeInterval(maxTangent / abs(velocity))
                initialTangent = 3 * remaining
            } else {
                // Keep at least a gentle push when chaining onto a nearly
                // finished tail so the next notch still feels immediate.
                let minTangent = 1.5 * abs(remaining)
                let preserved = max(abs(velocity) * CGFloat(duration), minTangent)
                initialTangent = remaining > 0 ? preserved : -preserved
            }
        } else {
            initialTangent = 3 * remaining
        }
        let glide = Glide(
            start: current, target: target, initialTangent: initialTangent, startTime: time, duration: duration)
        self.glide = glide
        // The glide draws the list from where it shows to where it lands.
        place(target, trailing: (current - target) * (documentView.isFlipped ? 1 : -1), in: scrollView)
        placedOrigin = clipView.bounds.origin.y
        play(glide, in: clipView)
        if wasIdle {
            scrollView.flashScrollers()
            watchBounds(of: clipView)
        }
        scheduleSettling(at: glide.endTime)
        return true
    }

    /// `origin` on the display's pixels, where AppKit lands each step, so the
    /// list comes to rest as sharp as it does without the glide.
    private func onPixels(_ origin: CGFloat, in scrollView: NSScrollView) -> CGFloat {
        let scale = scrollView.window?.backingScaleFactor ?? 1
        return (origin * scale).rounded() / scale
    }

    /// The nearest origin to `origin` the clip view can scroll to.
    private func reachable(origin: CGFloat, in clipView: NSClipView) -> CGFloat {
        var bounds = clipView.bounds
        bounds.origin.y = origin
        return clipView.constrainBoundsRect(bounds).origin.y
    }

    // MARK: - Actions - Motion

    /// Plays `glide` on the clip view's layer: the list, already scrolled to
    /// where the glide ends, is drawn where the glide puts it at each frame,
    /// an offset that eases to nothing as it lands.
    private func play(_ glide: Glide, in clipView: NSClipView) {
        guard let layer = clipView.layer else { return }
        // Which way the layer's y runs against the clip view's.
        let layerDirection = clipView.convertToLayer(NSPoint(x: 0, y: 1)).y - clipView.convertToLayer(.zero).y
        let steps = max(2, Int((glide.duration * Self.samplesPerSecond).rounded(.up)))
        let values = (0...steps).map { step in
            let time = glide.startTime + glide.duration * CFTimeInterval(step) / CFTimeInterval(steps)
            return NSNumber(value: Double((glide.target - glide.origin(at: time)) * layerDirection))
        }
        let animation = CAKeyframeAnimation(keyPath: "sublayerTransform.translation.y")
        animation.values = values
        animation.isAdditive = true
        animation.calculationMode = .linear
        animation.beginTime = layer.convertTime(glide.startTime, from: nil)
        animation.duration = glide.duration
        animation.fillMode = .backwards
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        // Takes the place of the glide's motion before it, which ends where
        // this one starts.
        layer.add(animation, forKey: Self.animationKey)
    }

    private func removeMotion(from scrollView: NSScrollView) {
        scrollView.contentView.layer?.removeAnimation(forKey: Self.animationKey)
    }

    /// Scrolls the list to `origin`, where a glide draws it `trail` behind.
    private func place(_ origin: CGFloat, trailing trail: CGFloat, in scrollView: NSScrollView) {
        let clipView = scrollView.contentView
        let scrolls = origin != clipView.bounds.origin.y
        changeTrail(to: trail, scrolls: scrolls)
        guard scrolls else { return }
        isPlacing = true
        defer { isPlacing = false }
        clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: origin))
        scrollView.reflectScrolledClipView(clipView)
    }

    /// Ends a glide where it shows, on the nearest pixel, since nothing else
    /// moves the list on from there.
    private func settle(in scrollView: NSScrollView) {
        guard let glide else { return }
        let clipView = scrollView.contentView
        if let placedOrigin, abs(clipView.bounds.origin.y - placedOrigin) <= 0.5 {
            let shown = glide.origin(at: CACurrentMediaTime())
            place(reachable(origin: onPixels(shown, in: scrollView), in: clipView), trailing: 0, in: scrollView)
        }
        removeMotion(from: scrollView)
        stop()
    }

    /// Ends the glide once its motion has played out, with the list where the
    /// glide put it.
    private func scheduleSettling(at time: CFTimeInterval) {
        settling?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let glide, glide.endTime <= CACurrentMediaTime() else { return }
            stop()
        }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, time - CACurrentMediaTime()), execute: work)
    }

    private func stop() {
        glide = nil
        placedOrigin = nil
        lastHitLocation = nil
        settling?.cancel()
        settling = nil
        stopWatchingBounds()
        changeTrail(to: 0, scrolls: false)
    }

    private func changeTrail(to trail: CGFloat, scrolls: Bool) {
        guard trail != self.trail else { return }
        self.trail = trail
        onTrailChange?(trail, scrolls)
    }

    // MARK: - Actions - Watching

    /// Watches `clipView` while a glide plays, so a move by the scroll bar, a
    /// reveal or another gesture ends the glide's motion at once rather than
    /// playing it on from wherever that move put the list.
    private func watchBounds(of clipView: NSClipView) {
        guard observedClipView !== clipView else { return }
        stopWatchingBounds()
        observedClipView = clipView
        clipViewWasPostingBoundsChanges = clipView.postsBoundsChangedNotifications
        clipView.postsBoundsChangedNotifications = true
        boundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: clipView, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.clipViewDidMove() }
        }
    }

    private func stopWatchingBounds() {
        if let boundsObserver { NotificationCenter.default.removeObserver(boundsObserver) }
        boundsObserver = nil
        observedClipView?.postsBoundsChangedNotifications = clipViewWasPostingBoundsChanges
        observedClipView = nil
    }

    private func clipViewDidMove() {
        guard !isPlacing, let scrollView, let placedOrigin,
            abs(scrollView.contentView.bounds.origin.y - placedOrigin) > 0.5
        else { return }
        removeMotion(from: scrollView)
        stop()
    }
}

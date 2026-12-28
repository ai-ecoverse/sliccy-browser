import AppKit
import SwiftUI

/// Precise scrolling moves the sidebar in points. Ordinary wheels retain the
/// shared one-intent-per-burst policy; momentum cannot start a second page.
@MainActor
final class SpacePagerGesture<Content: View> {
    private struct Sample {
        let timestamp: TimeInterval
        let position: CGFloat
    }

    private weak var viewport: SpacePagerViewport<Content>?
    private var monitor: Any?
    private var candidate: SpaceScrollGestureRecognizer?
    private var nativeToken: UInt?
    private var claimedGesture = false
    /// Whether the gesture under way has moved yet, so its first move can
    /// choose the axis.
    private var hasMoved = false
    private var samples: [Sample] = []
    /// Whether the gesture under way began where a swipe pages the Spaces.
    private var beganInside = false
    private var position: CGFloat = 0
    private let wheel = SpaceScrollGestureEventAdapter()

    init(viewport: SpacePagerViewport<Content>) { self.viewport = viewport }

    func attach(to window: NSWindow?) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        cancelCurrentGesture()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            return handle(event)
        }
    }

    /// Whether `event` stands where a swipe pages the Spaces: over the pager
    /// or over the window's blank chrome, which acts as its title bar,
    /// wherever the layout puts it.
    private func pages(at event: NSEvent, in window: NSWindow, viewport: SpacePagerViewport<Content>) -> Bool {
        guard !viewport.isHiddenOrHasHiddenAncestor, viewport.bounds.width > 0 else { return false }
        if viewport.gestureBounds.contains(viewport.convert(event.locationInWindow, from: nil)) { return true }
        guard let content = window.contentView, let frame = content.superview else { return false }
        return content.hitTest(frame.convert(event.locationInWindow, from: nil)) is BrowserWindowTitleBarSurfaceView
    }

    func cancelCurrentGesture() {
        candidate = nil
        nativeToken = nil
        claimedGesture = false
        hasMoved = false
        samples.removeAll(keepingCapacity: true)
        position = 0
        wheel.cancelCurrentGesture()
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let viewport, let window = viewport.window, event.window === window else { return event }
        // A gesture asks where it is as it begins, and a wheel at every
        // turn, rather than at every move.
        if event.momentumPhase.isEmpty,
            event.phase.isEmpty || event.phase.contains(.began) || event.phase.contains(.mayBegin)
        {
            beganInside = pages(at: event, in: window, viewport: viewport)
        }
        let inside = beganInside
        // Something laid over the window's stage, as the layout editor is,
        // keeps the wheel from paging the Spaces beneath it.
        let isLocked = viewport.isInteractionLocked || viewport.standsUnderInertCovering
        if event.phase.contains(.began) {
            candidate = inside && !isLocked ? SpaceScrollGestureRecognizer() : nil
            nativeToken = nil
            claimedGesture = false
            hasMoved = false
            position = 0
            samples = [Sample(timestamp: event.timestamp, position: 0)]
        }
        guard !isLocked else {
            // A swipe under way when the stage is covered settles back on
            // the Space it began on rather than staying part way.
            if let token = nativeToken {
                _ = viewport.endInteractiveMotion(velocity: 0, cancelled: true, token: token)
            }
            cancelCurrentGesture()
            return wheel.handle(
                event, isInside: inside, layoutDirection: viewport.layoutDirection,
                isEnabled: false, onStep: { _ in })
        }
        if !event.momentumPhase.isEmpty { return claimedGesture ? nil : event }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled), let token = nativeToken {
            if event.scrollingDeltaX != 0 {
                _ = move(event, token: token)
            }
            _ = viewport.endInteractiveMotion(
                velocity: velocity(at: event.timestamp), cancelled: event.phase.contains(.cancelled), token: token)
            nativeToken = nil
            candidate = nil
            return nil
        }
        if !event.hasPreciseScrollingDeltas || event.phase.isEmpty || viewport.reduceMotion {
            return wheel.handle(
                event, isInside: inside, layoutDirection: viewport.layoutDirection,
                onStep: viewport.step)
        }
        if event.phase.contains(.mayBegin) { return event }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            nativeToken = nil
            candidate = nil
            return claimedGesture ? nil : event
        }
        guard event.phase.contains(.began) || event.phase.contains(.changed) else { return event }
        let begins = nativeToken == nil
        if begins {
            guard inside, candidate != nil else {
                candidate = nil
                return event
            }
            // A scroll view that receives an event of a trackpad gesture keeps
            // the rest of that gesture to itself, and this monitor never sees
            // them. So a first move that leans sideways takes the swipe at
            // once. Any other move goes to the same recognizer as Reduce
            // Motion, which lets a swipe that starts with a slight vertical
            // movement still switch Spaces where no scroll view takes it.
            let firstMove = !hasMoved && (event.scrollingDeltaX != 0 || event.scrollingDeltaY != 0)
            if firstMove { hasMoved = true }
            if !(firstMove && abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)) {
                let input = SpaceScrollGestureEventAdapter.input(for: event, layoutDirection: viewport.layoutDirection)
                guard candidate?.consume(input, isInside: inside).consumesEvent == true else {
                    position += event.scrollingDeltaX
                    return event
                }
            }
            candidate = nil
            guard let token = viewport.beginInteractiveMotion() else { return event }
            nativeToken = token
            claimedGesture = true
        }
        guard let nativeToken else { return event }
        guard move(event, token: nativeToken, begins: begins) else {
            cancelCurrentGesture()
            return event
        }
        return nil
    }

    private func move(_ event: NSEvent, token: UInt, begins: Bool = false) -> Bool {
        position += event.scrollingDeltaX
        samples.append(Sample(timestamp: event.timestamp, position: position))
        samples.removeAll { $0.timestamp < event.timestamp - 0.08 }
        // The first update includes the travel before the axis was clear.
        return viewport?.updateInteractiveMotion(deltaX: begins ? position : event.scrollingDeltaX, token: token)
            ?? false
    }

    private func velocity(at timestamp: TimeInterval) -> CGFloat {
        guard let last = samples.last, timestamp - last.timestamp <= 0.08,
            let first = samples.first, last.timestamp > first.timestamp
        else { return 0 }
        return (last.position - first.position) / (last.timestamp - first.timestamp)
    }
}

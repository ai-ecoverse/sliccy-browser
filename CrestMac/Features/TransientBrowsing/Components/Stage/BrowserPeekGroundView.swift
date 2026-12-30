import AppKit
import QuartzCore
import SwiftUI

/// The dimmed ground a Peek's card floats on, which Core Animation fades.
///
/// It covers the whole surface the card moves across and dims all of it but
/// the strip its insets leave along each edge. It is also the way out of the
/// card: a press anywhere on it that meant to leave the card closes the
/// Peek, where the Peek allows that, and goes nowhere else.
@MainActor
final class BrowserPeekGroundView: BrowserStagePiece {
    // MARK: - Variables

    /// The stage the ground covers, whose card stands on it.
    weak var stage: BrowserPeekStage?
    /// The part of the ground that shows dimmed.
    private let dim = CALayer()
    /// The ground as the surface last gave it.
    private var scrim: BrowserTransientStageScrim?
    /// Whether a press began on the ground and has not ended.
    private var isPressed = false

    // MARK: - Initializers

    override init() {
        super.init()
        dim.backgroundColor = NSColor.black.cgColor
        dim.cornerCurve = .continuous
        layer?.addSublayer(dim)
        setAccessibilityElement(false)
        // Nothing shows until the ground fades in.
        fade(to: 0, at: CACurrentMediaTime(), along: nil)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Presses

    /// A press on the ground leaves the card even in a window that was not
    /// key, as a press on the card's page goes to the page.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { isPressed = false }
        guard isPressed, let scrim, scrim.allowsDismissal,
            bounds.contains(convert(event.locationInWindow, from: nil))
        else { return }
        scrim.dismiss()
    }

    // MARK: - Actions - Layout

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        placeDim()
        stage?.replayCard()
    }

    override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        stage?.replayCard()
    }

    /// Dims the ground inside its insets, rounded as the page beneath it.
    private func placeDim() {
        let insets = scrim?.insets ?? EdgeInsets()
        let shown = NSRect(
            x: insets.leading, y: insets.top,
            width: max(0, bounds.width - insets.leading - insets.trailing),
            height: max(0, bounds.height - insets.top - insets.bottom))
        let frame = convertToLayer(shown)
        let cornerRadius = scrim?.cornerRadius ?? 0
        guard dim.frame != frame || dim.cornerRadius != cornerRadius else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dim.frame = frame
        dim.cornerRadius = cornerRadius
        CATransaction.commit()
    }

    // MARK: - Mutators

    /// Shows `scrim`, fading to its opacity on its own curve where it fades
    /// in, and taking it at once otherwise.
    func show(_ scrim: BrowserTransientStageScrim) {
        self.scrim = scrim
        placeDim()
        let now = CACurrentMediaTime()
        let spring = scrim.fadesIn ? CrestMotion.quickPeekEntranceSpring : nil
        fade(to: scrim.opacity, at: now, along: scrim.reduceMotion ? nil : spring)
        playIfNeeded(from: now, step: Self.frameStep(on: window?.screen))
    }
}

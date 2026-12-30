import AppKit
import QuartzCore
import SwiftUI

/// Holds the Spaces' pages in the page area, and cuts them to the resting
/// frame's corners while they slide beneath it.
@MainActor
final class SpaceContentPagesView: NSView {
    // MARK: - Variables

    /// What shows of the pages while they slide: the page's own shape at
    /// rest, seam excluded, so no corner cuts across a page's straight edge.
    private let opening = CALayer()

    override var isFlipped: Bool { true }

    // MARK: - Initializers

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        opening.backgroundColor = .black
        opening.cornerCurve = .continuous
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Cutting

    /// Shows the pages only inside `frame`, or all of them without one.
    func cut(to frame: SpaceContentFrame?, direction: LayoutDirection) {
        guard let layer, frame != nil || layer.mask != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let frame else {
            layer.mask = nil
            return
        }
        let scale = window?.backingScaleFactor ?? 1
        opening.frame = convertToLayer(frame.pageRect(in: bounds, direction: direction, scale: scale))
        opening.cornerRadius = frame.pageCornerRadius
        if layer.mask !== opening { layer.mask = opening }
    }
}

import AppKit
import SwiftUI

/// Draws the resting frame's edge and shadow over the page area while the
/// Spaces' pages slide beneath it. Nothing of it takes the pointer.
@MainActor
final class SpaceContentFrameView: NSView {
    // MARK: - Types

    /// The surface every page wears, with no page in it.
    private struct Edge: View {
        let frame: SpaceContentFrame

        var body: some View {
            BrowserRootContentSurface(
                cornerRadius: frame.cornerRadius, seamWidth: frame.seamWidth, frameInsets: frame.insets,
                usesTransparentInnerSurface: true, showsBoundary: frame.showsBoundary
            ) {
                Color.clear
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // MARK: - Variables

    private let hostingView = NSHostingView(rootView: Edge(frame: SpaceContentFrame()))

    override var isFlipped: Bool { true }

    // MARK: - Initializers

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        isHidden = true
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        addSubview(hostingView)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        if hostingView.frame != bounds { hostingView.frame = bounds }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: - Actions - Showing

    /// Shows `frame`, or nothing without one.
    func show(_ frame: SpaceContentFrame?) {
        guard let frame else {
            isHidden = true
            return
        }
        if hostingView.frame != bounds { hostingView.frame = bounds }
        if hostingView.rootView.frame != frame { hostingView.rootView = Edge(frame: frame) }
        guard isHidden else { return }
        isHidden = false
        // Draw it with the first moving frame, not the one after.
        hostingView.layoutSubtreeIfNeeded()
    }
}

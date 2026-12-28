import AppKit
import SwiftUI

/// Controls that stand so close together that the tooltip of one would cover
/// the next, so each opens its own past them all: under or over them, or beside
/// them where they run down.
struct CrestTooltipCrowd {
    // MARK: - Types

    /// The view behind the controls, while it is on screen.
    @MainActor
    fileprivate final class Place {
        weak var view: NSView?
    }

    // MARK: - Variables

    /// The way out past the controls.
    let axis: Axis
    fileprivate let place: Place

    // MARK: - Initializers

    fileprivate init(axis: Axis, place: Place) {
        self.axis = axis
        self.place = place
    }

    /// The controls AppKit draws over `view`.
    @MainActor
    init(axis: Axis, over view: NSView) {
        self.init(axis: axis, place: Place())
        place.view = view
    }

    // MARK: - Actions - Measuring

    /// Where the controls stand on the screen, or nil for a tooltip in another
    /// window than theirs, as a popover opened from one of them is.
    @MainActor
    func frame(in window: NSWindow) -> CGRect? {
        guard let view = place.view, view.window === window else { return nil }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

/// Has the tooltips of the controls in what it modifies open past all of it,
/// out along `axis`; nil leaves them by their own controls, or by a crowd
/// around this one.
struct CrestTooltipCrowding: ViewModifier {
    // MARK: - Variables

    let axis: Axis?

    @Environment(\.tooltipCrowd) private var surrounding
    @State private var place = CrestTooltipCrowd.Place()

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .environment(\.tooltipCrowd, axis.map { CrestTooltipCrowd(axis: $0, place: place) } ?? surrounding)
            .background {
                if axis != nil { CrestTooltipCrowdHost(place: place) }
            }
    }
}

/// Stands behind the controls of a crowd, where it takes no clicks.
private struct CrestTooltipCrowdHost: NSViewRepresentable {
    // MARK: - Types

    final class PlaceView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    // MARK: - Variables

    let place: CrestTooltipCrowd.Place

    // MARK: - Actions - Presentation

    func makeNSView(context: Context) -> PlaceView {
        PlaceView()
    }

    func updateNSView(_ view: PlaceView, context: Context) {
        place.view = view
    }
}

// MARK: - Environment

extension EnvironmentValues {
    /// The crowd the controls here stand in, or nil where each has room for its
    /// tooltip under it.
    @Entry var tooltipCrowd: CrestTooltipCrowd?
}

import AppKit
import SwiftUI

/// Where a layout's button stands, which what it opens comes out of: a
/// popover, the share sheet. Like the Library, Downloads and Extensions
/// lists, what opens goes toward the window's free room, read as it opens,
/// so it follows the button wherever the layout moves or sizes it: beside a
/// rail, out over the page, and from anywhere else down from the window's
/// upper half or up from its lower half.
@MainActor
final class BrowserLayoutAnchor {
    // MARK: - Variables

    /// The native view behind the button, while it is on screen.
    fileprivate(set) weak var view: NSView?
    /// The edge of the window the button's bar or side stands along, or nil
    /// outside the layout.
    fileprivate(set) var edge: LayoutEdge?
    /// Whether the button stands in a rail.
    fileprivate(set) var isInRail = false

    /// The side of the button what it opens comes out of.
    var openingEdge: Edge {
        if let railFacesTrailing { return railFacesTrailing ? .trailing : .leading }
        return opensUp ? .top : .bottom
    }

    /// The same side of ``view``, as AppKit names it.
    var openingRectEdge: NSRectEdge {
        if let railFacesTrailing {
            let facesRight = railFacesTrailing == (view?.userInterfaceLayoutDirection != .rightToLeft)
            return facesRight ? .maxX : .minX
        }
        // An unflipped view's top is its largest y, a flipped view's its
        // least.
        return opensUp == (view?.isFlipped == true) ? .minY : .maxY
    }

    /// Whether the page lies toward the trailing side of the rail the button
    /// stands in, or nil outside a rail.
    private var railFacesTrailing: Bool? {
        guard isInRail, let edge else { return nil }
        return edge.inward.x > 0
    }

    /// Whether the button stands in the window's lower half, so what it
    /// opens grows up. Off screen, a bottom bar's grows up.
    private var opensUp: Bool {
        guard let view, let content = view.window?.contentView else { return (edge?.inward.y ?? 0) < 0 }
        let frame = view.convert(view.bounds, to: content)
        let middle = content.bounds.midY
        return content.isFlipped ? frame.midY > middle : frame.midY < middle
    }
}

/// Places a ``BrowserLayoutAnchor``'s view behind the button it stands for,
/// where it takes no clicks, and keeps the bar or side it stands in.
struct BrowserLayoutAnchorHost: NSViewRepresentable {
    // MARK: - Types

    /// A view that only marks where the button lies.
    final class AnchorView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    // MARK: - Variables

    let anchor: BrowserLayoutAnchor

    // MARK: - Actions - Presentation

    func makeNSView(context: Context) -> AnchorView {
        AnchorView()
    }

    func updateNSView(_ view: AnchorView, context: Context) {
        anchor.view = view
        anchor.edge = context.environment.browserLayoutEdge
        anchor.isInRail = context.environment.browserLayoutIsRail
    }
}

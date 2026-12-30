import SwiftUI
import UIKit

/// Registers the existing SwiftUI row as a native drag source. The anchor draws
/// nothing and receives no touches; one host interaction arbitrates native
/// dragging with the row's existing buttons, scrolling, and context menu.
struct BrowserMobileDragSource<Preview: View>: UIViewRepresentable {
    var previewShape: BrowserTabDragPreviewShape?
    /// Where what the row lifts stands in the window, for a handle that lifts
    /// more than itself, or nil for one that lifts just itself.
    var liftedFrame: (() -> CGRect?)?
    /// Begins the drag, or answers nil when the row may not leave its place.
    let begin: () -> BrowserMobileDragSession?
    @ViewBuilder let preview: (CGFloat) -> Preview

    @Environment(\.browserDragSourcesAreCovered) private var isCovered

    func makeUIView(context: Context) -> BrowserMobileDragAnchor {
        let view = BrowserMobileDragAnchor()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: BrowserMobileDragAnchor, context: Context) {
        view.begin = begin
        view.isCovered = isCovered
        view.liftedFrame = liftedFrame
        let environment = context.environment
        // A card travels as itself, and turns into what any tab does over a
        // list that takes it in another shape.
        let card = previewShape == nil || previewShape == .row ? environment.browserDragCard : nil
        view.makePreview = { width, scale, count in
            if let image = card?.image(in: environment, scale: scale) {
                return Self.picture(
                    of: Image(decorative: image, scale: scale), carrying: count, in: environment, scale: scale)
            }
            return Self.picture(
                of: preview(width).frame(width: previewShape == nil ? width : nil), carrying: count,
                in: environment, scale: scale, proposing: ProposedViewSize(width: width, height: nil))
        }
        view.previewShape = previewShape
        view.connect()
        view.refreshPreview()
    }

    // MARK: - Actions - Drawing

    /// A picture of `content`, over the edges of the rest when the drag carries
    /// more than one tab.
    private static func picture(
        of content: some View, carrying count: Int, in environment: EnvironmentValues, scale: CGFloat,
        proposing size: ProposedViewSize = .unspecified
    ) -> UIImageView {
        let renderer = ImageRenderer(
            content: Group {
                if count > 1 {
                    BrowserSelectionDragStack(count: count) { content }
                } else {
                    content
                }
            }
            .environment(\.self, environment))
        renderer.proposedSize = size
        renderer.scale = scale
        return UIImageView(image: renderer.uiImage)
    }
}

final class BrowserMobileDragAnchor: UIView {
    var begin: (() -> BrowserMobileDragSession?)?
    var liftedFrame: (() -> CGRect?)?
    /// Draws what a drag shows for a row's width, the screen's scale and how
    /// many tabs it carries.
    var makePreview: ((_ width: CGFloat, _ scale: CGFloat, _ count: Int) -> UIView)?
    var previewShape: BrowserTabDragPreviewShape?
    /// Whether something stands over the row, which then lifts nothing.
    var isCovered = false
    private weak var router: BrowserMobileDragRouter?

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    func refreshPreview() {
        router?.refreshPreview(for: self)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        connect()
    }

    func connect() {
        guard let window else {
            router?.remove(self)
            router = nil
            return
        }
        var ancestor = superview
        while let view = ancestor, !view.interactions.contains(where: { $0 is UIContextMenuInteraction }) {
            ancestor = view.superview
        }
        // UIKit pairs drag and context-menu interactions on the same view.
        // Discover the public interaction, without depending on a hosting class.
        let next = BrowserMobileDragRouter.forView(ancestor ?? window)
        guard router !== next else { return }
        router?.remove(self)
        next.add(self)
        router = next
    }

    /// Where what a drag from here lifts stands in `window`: the handle, unless
    /// it lifts more than itself.
    func sourceFrame(in window: UIWindow) -> CGRect {
        liftedFrame?() ?? convert(bounds, to: window)
    }

    /// Clipping and hidden ancestors matter for offscreen rows and Space pages.
    func visibleFrame(in window: UIWindow) -> CGRect {
        var frame = convert(bounds, to: window)
        var ancestor: UIView? = self
        while let view = ancestor {
            guard !view.isHidden, view.alpha > 0 else { return .null }
            if view.clipsToBounds {
                frame = frame.intersection(view.convert(view.bounds, to: window))
            }
            ancestor = view.superview
        }
        return frame.intersection(window.bounds)
    }
}

extension EnvironmentValues {
    /// Whether something stands over the rows around, as an open tab group
    /// does over its list, so that no drag lifts them from under it.
    @Entry var browserDragSourcesAreCovered = false
}

extension View {
    /// Lets a drag lift the view while `isEnabled`. The view stays the same one
    /// as that changes.
    func browserMobileDraggable<Preview: View>(
        previewShape: BrowserTabDragPreviewShape? = nil,
        isEnabled: Bool = true,
        liftedFrame: (() -> CGRect?)? = nil,
        begin: @escaping () -> BrowserMobileDragSession?,
        @ViewBuilder preview: @escaping (CGFloat) -> Preview
    ) -> some View {
        background {
            if isEnabled {
                BrowserMobileDragSource(
                    previewShape: previewShape, liftedFrame: liftedFrame, begin: begin, preview: preview)
            }
        }
    }
}

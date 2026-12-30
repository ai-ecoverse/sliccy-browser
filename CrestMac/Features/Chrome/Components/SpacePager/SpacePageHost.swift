import AppKit
import SwiftUI

/// The hosting view inherits its environment through the representable's native
/// hierarchy. Copying the parent's entire EnvironmentValues back into this root
/// duplicates propagation through every row on native geometry/focus updates.
/// Only the window's shared objects travel with the root, because views require
/// them and a page can be built before it has inherited them.
struct SpacePageRoot<Content: View>: View {
    let content: Content
    /// The Space and profile the root was built for. A Space keeps its page
    /// when it joins or leaves a group; the page takes a root for the new
    /// profile then rather than being built again.
    let assignment: BrowserSpaceRuntimeAssignment
    let objects: SpacePageObjects
    var contentPresentation = SpaceContentPresentation.interactive
    /// Whether the page slides beneath a frame that stands still over it.
    var passesUnderFrame = false
    /// What glides the page as the top of the page moves, where the pager
    /// moves its pages itself.
    var topGlide: (any BrowserPageTopGlide)?
    /// What slides the page's content across on its host's layer.
    var slide: SpacePageSlide?

    var body: some View {
        content
            .environment(\.spaceContentPresentation, contentPresentation)
            .environment(\.browserPagePassesUnderFrame, passesUnderFrame)
            .environment(\.browserPageTopGlide, topGlide)
            .environment(\.spacePageSlide, slide)
            .environment(objects.sidebarInteraction)
            .environment(objects.extensionSidePanel)
            .environment(objects.downloadFeedback)
            .environment(objects.passkeyAccess)
            .environment(objects.softwareUpdates)
            .environment(objects.agentEndpoint)
            .environment(objects.devTools)
            .environment(objects.core)
            .environment(\.spaceSidebarBands, objects.sidebarBands)
    }
}

@MainActor
final class SpacePageHost<Content: View>: NSView {
    // MARK: - Variables

    let hostingView: NSHostingView<SpacePageRoot<Content>>
    private lazy var slide = SpacePageSlide(host: self)

    /// The root the page shows, which carries the host's slide.
    var root: SpacePageRoot<Content> {
        get { hostingView.rootView }
        set {
            var root = newValue
            root.slide = slide
            hostingView.rootView = root
        }
    }

    // MARK: - Initializers

    init(root: SpacePageRoot<Content>) {
        hostingView = NSHostingView(rootView: root)
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        hostingView.autoresizingMask = [.width, .height]
        hostingView.rootView.slide = slide
        addSubview(hostingView)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { return nil }

    // MARK: - Actions - Layout

    override func layout() {
        super.layout()
        if hostingView.frame != bounds { hostingView.frame = bounds }
    }

    /// A retained page lies beside the viewport, where AppKit would count
    /// none of it visible: a list inside it would let go of its rows there
    /// and make them all again in the first frame of a slide that brings the
    /// page in. The page counts itself whole, so its rows stay ready.
    override var visibleRect: NSRect { bounds }
}

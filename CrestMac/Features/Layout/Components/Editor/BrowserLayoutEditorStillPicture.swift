import AppKit
import SwiftUI

/// `content` as an image of itself, at the size it is given. The editor's tray
/// shows live pieces scaled down, and SwiftUI lays a live piece out again
/// wherever it scrolls to; an image only moves. The content stays live out of
/// sight, and the image is drawn again when it changes.
struct BrowserLayoutEditorStillPicture<Content: View>: NSViewRepresentable {
    // MARK: - Variables

    /// Whose the content is, where it shows something of its own. The image of
    /// one never stands in for another's while that is drawn.
    var subject: AnyHashable?
    @ViewBuilder let content: Content

    // MARK: - Actions - Hosting

    func makeNSView(context: Context) -> BrowserLayoutEditorStillPictureView<Content> {
        BrowserLayoutEditorStillPictureView(still(in: context), of: subject)
    }

    func updateNSView(_ picture: BrowserLayoutEditorStillPictureView<Content>, context: Context) {
        picture.show(still(in: context), of: subject)
    }

    private func still(in context: Context) -> BrowserLayoutEditorStillContent<Content> {
        BrowserLayoutEditorStillContent(content: content, environment: context.environment)
    }
}

/// The content of an image, in the environment the image stands in.
struct BrowserLayoutEditorStillContent<Content: View>: View {
    // MARK: - Variables

    let content: Content
    let environment: EnvironmentValues

    // MARK: - Actions - Presentation

    var body: some View {
        content
            // An image shows only where a change ends, never a step on the way.
            .transaction { change in
                change.disablesAnimations = true
                change.animation = nil
            }
            .environment(\.self, environment)
    }
}

/// The view that shows the image, and has the content drawn again.
final class BrowserLayoutEditorStillPictureView<Content: View>: NSView {
    // MARK: - Types

    /// Holds the live content, and says when it has something new to show.
    private final class Stage: NSHostingView<BrowserLayoutEditorStillContent<Content>> {
        var changed: (() -> Void)?

        override var needsLayout: Bool {
            didSet { if needsLayout { changed?() } }
        }
    }

    // MARK: - Variables

    /// Whose the content is.
    private var subject: AnyHashable?
    private let stage: Stage
    /// Holds the stage in its window.
    private let wings = NSView()
    /// Never shown: a view draws only in a window.
    private let backstage = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
    /// Whether the image is due to be drawn again.
    private var isStale = false
    /// Whether the content is being laid out for the image, which it says it
    /// needs as it is.
    private var isLayingOut = false

    // MARK: - Initializers

    init(_ content: BrowserLayoutEditorStillContent<Content>, of subject: AnyHashable?) {
        stage = Stage(rootView: content)
        self.subject = subject
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        setAccessibilityElement(false)
        stage.safeAreaRegions = []
        stage.sizingOptions = []
        stage.changed = { [weak self] in
            guard let self, !isLayingOut else { return }
            redraw()
        }
        backstage.isReleasedWhenClosed = false
        backstage.isExcludedFromWindowsMenu = true
        backstage.backgroundColor = .clear
        backstage.isOpaque = false
        wings.wantsLayer = true
        wings.addSubview(stage)
        backstage.contentView = wings
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Drawing

    func show(_ content: BrowserLayoutEditorStillContent<Content>, of subject: AnyHashable?) {
        if subject != self.subject {
            self.subject = subject
            layer?.contents = nil
        }
        stage.rootView = content
        redraw()
    }

    override func setFrameSize(_ size: NSSize) {
        let changes = size != frame.size
        super.setFrameSize(size)
        if changes { redraw() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        redraw()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        redraw()
    }

    /// Draws the image once, however many changes come together, and outside
    /// Core Animation's own pass, which the camera can't draw in.
    private func redraw() {
        guard !isStale else { return }
        isStale = true
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated { self?.draw() }
        }
    }

    private func draw() {
        isStale = false
        guard let window, !bounds.isEmpty else { return }
        // On the screen the image shows on, so it is drawn at that screen's
        // scale and in its colours.
        backstage.setFrame(CGRect(origin: window.frame.origin, size: bounds.size), display: false)
        isLayingOut = true
        stage.frame = wings.bounds
        wings.layoutSubtreeIfNeeded()
        wings.displayIfNeeded()
        isLayingOut = false
        // What laying it out changed shows in the next image.
        if stage.needsLayout { redraw() }
        guard let live = stage.layer else { return }
        let subject = subject
        BrowserLayoutEditorStillCamera.shared?.draw(
            live, scale: window.backingScaleFactor,
            colors: window.colorSpace?.cgColorSpace ?? CGColorSpaceCreateDeviceRGB()
        ) { [weak self] image in
            guard let self, self.subject == subject else { return }
            layer?.contents = image
        }
    }

    // MARK: - Actions - Input

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

import Foundation

/// Optional engine hooks. The host owns AppKit attachment and focus; an
/// adapter owns engine-specific observers such as WebKit's link-hover overlay.
@MainActor
protocol BrowserNativePageSurfaceLifecycle: AnyObject {
    func didAttach(to host: BrowserWebHostView)
    /// The view leaves `host`, for another host or out of its window. A view
    /// moving to another host in the same window stays on screen throughout.
    func willDetach(from host: BrowserWebHostView)
    /// The host showing this view changed how it shows its page, as its
    /// Space did, while the view stayed in it; see
    /// `BrowserWebHostView.presentation`.
    func presentationDidChange(in host: BrowserWebHostView)
    func presentationGeometryDidChange()
    /// Whether a page this view gives way to should stay on screen above the
    /// view that replaces it until that one has drawn. An engine whose page
    /// draws nothing for a few frames after it is shown again sets it, so a
    /// tab switch never shows the page's bare background in between.
    var holdsReplacedPageUntilDrawn: Bool { get }
}

extension BrowserNativePageSurfaceLifecycle {
    func presentationDidChange(in host: BrowserWebHostView) {}
    func presentationGeometryDidChange() {}
    var holdsReplacedPageUntilDrawn: Bool { false }
}

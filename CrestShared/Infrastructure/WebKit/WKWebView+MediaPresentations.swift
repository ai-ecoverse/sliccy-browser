import WebKit

extension WKWebView {
    // MARK: - Static Variables

    /// The block WebKit calls once a page's media presentations have closed.
    ///
    /// WebKit on macOS 15 and early releases of macOS 26 and iOS 26 keeps this
    /// block without retaining it and calls it only when the presentation
    /// ends, after a block Swift made for the call is gone, which crashes
    /// Crest. This one lives as long as Crest does.
    private static let mediaPresentationsClosed: AnyObject = {
        let closed: @convention(block) () -> Void = {}
        return unsafeBitCast(closed, to: AnyObject.self)
    }()

    // MARK: - Actions - Media

    /// Closes the page's Picture in Picture and full-screen video.
    func closeMediaPresentations() {
        // Swift would wrap the block in one of its own, which WebKit would
        // outlive, so the call hands over the block itself.
        perform(
            #selector(WKWebView.closeAllMediaPresentations(completionHandler:)), with: Self.mediaPresentationsClosed)
    }
}

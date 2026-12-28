#if SLICCY && os(macOS)
    import AppKit

    /// Picture in Picture in Sliccy Browser for Mac, which shows WebKit's video
    /// in the system's own window. Upstream's presenter puts Crest's window in
    /// its place by loading a private framework, which an app from the App
    /// Store can't. So this one only remembers which page's video floats, for
    /// the page pool to bring its tab back.
    @MainActor
    enum BrowserPictureInPicturePresenter {
        // MARK: - Static Variables

        static let installed = false
        private weak static var enteredPage: BrowserPage?

        /// The page whose video floated by itself, while it floats.
        static var automaticallyFloatedPage: BrowserPage? {
            guard let page = enteredPage,
                (page.pictureInPicture as? BrowserPictureInPicturePageController)?
                    .automaticPresentationRequestID != nil
            else { return nil }
            return page
        }

        // MARK: - Actions - App

        /// The system's window has no button for settings.
        static func configure(
            findSourcePage _: @escaping (NSView) -> BrowserPage?,
            openSettings _: @escaping (BrowserPage?, NSWindow?) -> Void
        ) {}

        static func webKitEntered(from page: BrowserPage) { enteredPage = page }

        /// The system draws its window's video.
        static func refreshVideoSurface() {}
    }
#endif

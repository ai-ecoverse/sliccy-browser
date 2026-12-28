#if SLICCY && os(macOS)
    /// The release line whose notes Sliccy Browser for Mac links to. It takes
    /// its changes from Crest's main branch, as Crest's Mac nightlies do.
    enum BrowserPlatformReleaseChannel {
        static func current() async -> BrowserReleasePage.Channel { .nightly }
    }
#endif

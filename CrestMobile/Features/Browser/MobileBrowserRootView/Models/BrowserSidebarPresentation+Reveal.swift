extension BrowserSidebarPresentation {
    /// The place a hidden sidebar comes back to on this device.
    ///
    /// Touch floats it over the page, where a finger on it keeps it up and one
    /// nobody touches goes away by itself. On visionOS it comes back beside the
    /// page and stays: no app is told where a person looks there, so a sidebar
    /// being read would look like one left alone and go away mid-read.
    static var revealed: BrowserSidebarPresentation {
        #if os(visionOS)
            .docked
        #else
            .floating
        #endif
    }
}

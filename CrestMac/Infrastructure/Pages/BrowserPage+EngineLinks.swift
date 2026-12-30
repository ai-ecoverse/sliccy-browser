import AppKit

/// Link destinations for an engine that asks the core about its links itself.
extension BrowserPage {
    /// Opens the Peek the core chose for a link the engine kept in the page.
    /// A page that has no tab to open it from, or is out of its window, drops
    /// the link its engine staged for the Peek's first load.
    func openRequestedPeek(
        to destination: URL, decision: LinkNavigationDecision, stagedLink: BrowserEngineNavigation?
    ) {
        guard nativeView.window != nil,
            let request = decision.peekRequest(
                destinationURL: destination, context: linkNavigationContext, engineNavigation: stagedLink)
        else {
            if let stagedLink { corePage.discardStagedLink(stagedLink) }
            return
        }
        openPeek(request)
    }
}

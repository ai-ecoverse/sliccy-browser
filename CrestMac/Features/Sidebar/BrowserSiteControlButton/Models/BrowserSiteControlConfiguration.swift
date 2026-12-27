import Foundation

struct BrowserSiteControlConfiguration {
    let page: BrowserPage
    /// The page's Space in the read model, which the engine's extension
    /// controls act for.
    let space: SpaceModel
    let selectedTabID: UUID?
    let presentationChanged: (Bool) -> Void
    let contextMenuPresentationChanged: (Bool) -> Void
    /// Whether the control opens on its own for the page's requests. Only
    /// one control in a window does: one that doesn't still opens when
    /// pressed.
    var presentsRequests = true
}

import SwiftUI

/// Everything the root sidebar owns, handed to the shell that lays it out.
///
/// The root holds the pending page selection and the search for each Library
/// section. Each shell lays out its own chrome and the current page.
///
/// The Spaces are read here rather than in each consumer so Observation tracks
/// them once, in the root's body, for every view the shell hangs off this.
@MainActor
struct BrowserSidebarContext {
    /// The drag, the rows' places and the selection the sidebar shares with
    /// the window, or a detached one where a picture of it is drawn apart.
    var sidebarInteraction: BrowserSidebarInteractionState
    let browser: BrowserStore
    let pageAccess: BrowserSidebarPageAccess
    let spaceAccess: BrowserSpaceAccessController

    /// What the hosting shell can do, resolved once by the host, and
    /// narrowed by a view that draws one Space's page apart.
    var capabilities: BrowserInteractionCapabilities

    /// The Spaces the sidebar may show, with the ones being deleted left out.
    let availableSpaces: [SpaceModel]

    let utilityPresentation: BrowserUtilityPresentationState
    let utilityActions: BrowserUtilityListActions
    let utilitySearchText: Binding<String>

    /// Where this shell puts the presentation the chrome asks for.
    let chromeActions: BrowserSidebarChromeActions

    /// Moves the selection, and whatever page presentation follows from it.
    let selectSpace: (UUID) -> Void

    /// Dismisses an open utility surface because the reader tapped the sidebar
    /// itself rather than anything in it.
    let dismissUtilityOnBlankSpace: () -> Void
}

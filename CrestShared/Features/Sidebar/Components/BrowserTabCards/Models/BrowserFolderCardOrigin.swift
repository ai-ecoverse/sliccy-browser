import CoreGraphics

/// The card a tab group opens from: the group, the list its card stands in,
/// and how and where that card stands.
struct BrowserFolderCardOrigin {
    let folder: FolderStateModel
    let context: BrowserSidebarListContext
    let card: BrowserTabCard
    /// Where the card is, now and as the group closes back into it.
    let place: BrowserFolderCardPlace
}

/// Where a tab group's card lies in the window. It changes as the list
/// scrolls, and is kept by reference so that nothing redraws for it.
@MainActor
final class BrowserFolderCardPlace {
    // MARK: - Variables

    /// Where the card last measured itself.
    var measuredFrame: CGRect?
    /// Whether its list draws the card now.
    var isDrawn = false

    /// Where the card lies now, or nil while its list draws none.
    var frame: CGRect? { isDrawn ? measuredFrame : nil }
}

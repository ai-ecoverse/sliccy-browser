import SwiftUI

/// What every card of the Space manager reads: the window's store, its pages,
/// who may see each Space, the drag in progress, what the cards do, and what
/// the cards draw their Spaces' sidebar pages with: the size every card takes,
/// a sidebar context of their own, and their own namespaces.
@MainActor
struct BrowserSpaceBoardContext {
    let browser: BrowserStore
    let pages: BrowserPagePool
    let spaceAccess: BrowserSpaceAccessController
    let drag: BrowserSpaceBoardDrag
    let actions: BrowserSpaceBoardActions
    /// How large every card is: as wide as the window's sidebar and as tall
    /// as the board leaves room for, so laying the cards out side by side
    /// never measures what they hold, as the window's sidebar pages are laid
    /// out.
    let cardSize: CGSize
    /// How far one card's place on the board is from the next's.
    var stride: CGFloat { cardSize.width + BrowserSpaceBoardMetrics.gap }
    /// Whether a Space's settings show beside its card, while no card is
    /// picked up.
    let isEditing: Bool
    /// What the cards' sidebar pages read, as the window's sidebar pages read
    /// the window's: what the rows act through and where Edit Space goes.
    let sidebar: BrowserSidebarContext
    let commandSurfaceNamespace: Namespace.ID
    let tabPromotionNamespace: Namespace.ID
}

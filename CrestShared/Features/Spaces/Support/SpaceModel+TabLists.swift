import Foundation

/// A Space's tabs by where they sit, in the Space's order, for the views that
/// draw a Space no window shows: a preview, a draft or an import under review.
/// A window's sidebar reads its lists from `sidebar` instead.
extension SpaceModel {
    // MARK: - Variables

    var pinnedTabs: [TabStateModel] { tabs.models.filter { $0.placement == .pinned } }
    var currentTabs: [TabStateModel] { tabs.models.filter { !$0.placement.isDurable } }
}

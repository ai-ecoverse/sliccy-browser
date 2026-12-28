import Foundation

/// The part of a split's one row that a tab takes on a touch shell, where it
/// draws with insets of its own and shows its close button only where there is
/// room. A row that has the sidebar's width to itself has none.
struct BrowserSidebarSplitShare: Equatable, Sendable {
    /// Whether the part is wide enough for the close button beside the title.
    let fitsControl: Bool
}

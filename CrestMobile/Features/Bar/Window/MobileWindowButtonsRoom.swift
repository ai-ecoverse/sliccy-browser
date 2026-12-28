import CoreGraphics

/// The room a window's layout leaves for the window's own buttons, which the
/// system lays over one of its top corners.
struct MobileWindowButtonsRoom: Equatable, Sendable {
    // MARK: - Static Variables

    static let none = Self(overTabList: 0, overSidebar: 0, overPage: 0, overPageBesideSidebar: 0)

    // MARK: - Variables

    /// Over the tab list where it has the whole window.
    let overTabList: CGFloat
    /// Over the sidebar, where its own layout doesn't already leave it.
    let overSidebar: CGFloat
    /// Over a page with no sidebar beside it, and over one that has.
    let overPage: CGFloat
    let overPageBesideSidebar: CGFloat
}

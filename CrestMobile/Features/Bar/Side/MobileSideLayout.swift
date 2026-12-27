import CoreGraphics

/// The sizes of what stands beside the page of a phone on its side: the bar's
/// buttons in a column, and the tabs that open from it.
enum MobileSideLayout {
    // MARK: - Static Variables - Column

    /// How many buttons the column holds, besides the one that puts them away.
    static let places = 6
    static let columnWidth: CGFloat = 46
    /// How far the column stands from the display's edge.
    static let columnInset: CGFloat = 8
    /// The least room between the column and the page.
    static let pageGap: CGFloat = 4
    /// How wide a strip the page gives the column where the display has none.
    static let madeStripWidth: CGFloat = 62
    /// The room between two pieces of the column's glass.
    static let plateSpacing: CGFloat = 8
    static let siteIconSize: CGFloat = 22
    /// How far out the buttons slide as they go away.
    static let buttonTravel: CGFloat = 60
    /// How far a finger goes across the column before the tabs follow it.
    static let swipeDistance: CGFloat = 24

    // MARK: - Static Variables - Tabs

    static let tabsWidth: CGFloat = 306
    /// How far the tabs stand from the strip, and from the display's top and
    /// bottom.
    static let tabsGap: CGFloat = 4
    static let tabsInset: CGFloat = 10
    static let tabsCornerRadius: CGFloat = 26
    /// How far from the column's side the tabs slide in.
    static let tabsTravel: CGFloat = 40

    // MARK: - Static Variables - Palette

    static let paletteMaximumWidth: CGFloat = 440
    static let paletteInset: CGFloat = 10
}

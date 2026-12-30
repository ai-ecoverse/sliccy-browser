import CoreGraphics

/// How the system stands the buttons of a toolbar down the side of iPhone Duo,
/// which nothing tells. An editor that draws them itself, so a finger can pick
/// one up, stands them the same way.
enum MobileSystemColumn {
    /// A button's side, which is also how wide a piece of glass is, and the
    /// size of its glyph.
    static let button: CGFloat = 48
    static let glyph: CGFloat = 22
    /// The room between two buttons that share a piece of glass, and between
    /// two pieces of glass.
    static let buttonGap: CGFloat = 4
    static let groupGap: CGFloat = 12
    /// How far the glass stands in from the page's side.
    static let pageInset: CGFloat = 12
    /// How far from the display's top the first button starts, under the
    /// clock, and on the closed display under the camera too.
    static let openTop: CGFloat = 124
    static let closedTop: CGFloat = 174
    /// How far from the open display's bottom the last button ends.
    static let openBottom: CGFloat = 25

    /// How long a piece of glass is that holds `count` buttons.
    static func length(of count: Int) -> CGFloat {
        CGFloat(count) * button + CGFloat(max(count - 1, 0)) * buttonGap
    }
}

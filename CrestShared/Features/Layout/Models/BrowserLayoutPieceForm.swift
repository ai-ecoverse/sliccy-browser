import SwiftUI

/// How a piece stands where it is placed: across a bar or a side's button
/// row, down a side's column, or in a rail.
struct BrowserLayoutPieceForm: Equatable {
    // MARK: - Static Variables

    /// In a bar along the page's top or bottom.
    static let bar = BrowserLayoutPieceForm(isAcross: true, isRail: false, isInSide: false)
    /// In a button row across a side.
    static let row = BrowserLayoutPieceForm(isAcross: true, isRail: false, isInSide: true)
    /// Down a side's column, as wide as the side.
    static let column = BrowserLayoutPieceForm(isAcross: false, isRail: false, isInSide: true)
    /// In a narrow rail of icons.
    static let rail = BrowserLayoutPieceForm(isAcross: false, isRail: true, isInSide: true)
    /// Held at an end of the address field, as small as the field's own
    /// buttons.
    static let held = BrowserLayoutPieceForm(isAcross: true, isRail: false, isInSide: false, isHeld: true)

    // MARK: - Variables

    /// Whether the piece lies along a row rather than down a column.
    let isAcross: Bool
    /// Whether the piece draws as an icon in a rail.
    let isRail: Bool
    /// Whether the piece stands in a side.
    let isInSide: Bool
    /// Whether the piece is a button the address field holds.
    var isHeld = false

    /// Whether the piece lies across a bar, or in the address field, rather
    /// than in a side.
    var standsInBar: Bool { isAcross && !isInSide }

    /// The form the core sizes and measures the piece in: a rail's, a
    /// line's across a bar or a row, or a wide side's column.
    var layoutForm: LayoutForm { isRail ? .rail : isAcross ? .row : .column }
}

import Foundation

/// Where the room a lift makes in a list stands, as the core lays it out:
/// before or after one of the list's rows, or where the list ends while it
/// has no other row.
enum BrowserSidebarReorderGapAnchor: Equatable, Sendable {
    case before(BrowserSidebarReorderItemID)
    case after(BrowserSidebarReorderItemID)
    case emptySection

    // MARK: - Variables

    /// The row the room stands beside, or nil in a list with no other row.
    var rowID: BrowserSidebarReorderItemID? {
        switch self {
        case .before(let row), .after(let row): row
        case .emptySection: nil
        }
    }

    // MARK: - Actions - Indicating

    /// The side of the row `id` the room stands on, or nil where it stands
    /// beside another.
    func side(of id: BrowserSidebarReorderItemID) -> BrowserSidebarReorderIndicator.Side? {
        switch self {
        case .before(let row): row == id ? .before : nil
        case .after(let row): row == id ? .after : nil
        case .emptySection: nil
        }
    }
}

extension CarryBeforeRow {
    // MARK: - Variables

    var gapAnchor: BrowserSidebarReorderGapAnchor { .before(BrowserSidebarReorderItemID(row)) }
}

extension CarryAfterRow {
    // MARK: - Variables

    var gapAnchor: BrowserSidebarReorderGapAnchor { .after(BrowserSidebarReorderItemID(row)) }
}

extension CarryInEmptyList {
    // MARK: - Variables

    var gapAnchor: BrowserSidebarReorderGapAnchor { .emptySection }
}

extension CarryAnchor {
    // MARK: - Variables

    /// Where the room stands, as the sidebar draws it.
    var gapAnchor: BrowserSidebarReorderGapAnchor {
        switch self {
        case .carryBeforeRow(let anchor): anchor.gapAnchor
        case .carryAfterRow(let anchor): anchor.gapAnchor
        case .carryInEmptyList(let anchor): anchor.gapAnchor
        }
    }
}

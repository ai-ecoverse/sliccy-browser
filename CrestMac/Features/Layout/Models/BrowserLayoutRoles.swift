import SwiftUI

// The core's roles of a layout's pieces, and the ways its buttons draw, as the
// Mac's views tell them apart: each member a case, reached through the core's
// visitor, so a member the core adds fails to compile until the Mac draws it.

/// A member of the core's `LayoutPieceRole`.
enum BrowserLayoutRole {
    case windowControls
    case command
    case addressField
    case pinnedTiles
    case pinnedCells
    case tabList
    case spaceSwitcher
    case spaceSelector
    case widgetDeck
    case emptyRoom

    // MARK: - Initializers

    @MainActor init(_ role: LayoutPieceRole) {
        self = role.visit(with: Visitor())
    }

    // MARK: - Actions - Paging

    /// How far the Spaces of a group show a piece of this role alike, which
    /// the pager holds still as it slides between them: what stands for the
    /// whole window, and the extensions a group pins together, always; its
    /// pinned tabs while it shares them; what shows one Space's own, never.
    var sharing: SpaceSidebarBands.Sharing {
        switch self {
        case .windowControls, .command, .spaceSwitcher, .widgetDeck, .emptyRoom, .pinnedCells: .group
        case .pinnedTiles: .pins
        case .addressField, .tabList, .spaceSelector: .none
        }
    }

    // MARK: - Types

    private struct Visitor: LayoutPieceRoleVisitor {
        func windowControls() -> BrowserLayoutRole { .windowControls }
        func command() -> BrowserLayoutRole { .command }
        func addressField() -> BrowserLayoutRole { .addressField }
        func pinnedTiles() -> BrowserLayoutRole { .pinnedTiles }
        func pinnedCells() -> BrowserLayoutRole { .pinnedCells }
        func tabList() -> BrowserLayoutRole { .tabList }
        func spaceSwitcher() -> BrowserLayoutRole { .spaceSwitcher }
        func spaceSelector() -> BrowserLayoutRole { .spaceSelector }
        func widgetDeck() -> BrowserLayoutRole { .widgetDeck }
        func emptyRoom() -> BrowserLayoutRole { .emptyRoom }
    }
}

/// A member of the core's `CommandButtonView`.
enum BrowserLayoutButtonView {
    case plain
    case historyStep
    case reload
    case siteControls
    case library
    case downloads
    case extensions

    // MARK: - Initializers

    @MainActor init(_ view: CommandButtonView) {
        self = view.visit(with: Visitor())
    }

    // MARK: - Types

    private struct Visitor: CommandButtonViewVisitor {
        func plain() -> BrowserLayoutButtonView { .plain }
        func historyStep() -> BrowserLayoutButtonView { .historyStep }
        func reload() -> BrowserLayoutButtonView { .reload }
        func siteControls() -> BrowserLayoutButtonView { .siteControls }
        func library() -> BrowserLayoutButtonView { .library }
        func downloads() -> BrowserLayoutButtonView { .downloads }
        func extensions() -> BrowserLayoutButtonView { .extensions }
    }
}

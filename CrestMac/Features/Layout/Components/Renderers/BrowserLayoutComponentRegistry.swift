import SwiftUI

/// The renderer each role of piece draws with, and what it draws: a placed
/// piece, or what the component adds outside one, its row in a More menu or
/// its mark in a preset's picture. The core's role names its own through the
/// role's visitor, so a role the core adds fails to compile until the Mac has
/// a renderer for it, and a new kind of component is a renderer of its own and
/// its entry here.
struct BrowserLayoutComponentRegistry: View {
    // MARK: - Types

    /// What a renderer draws.
    enum Aspect {
        /// A placed piece, in the slot its host gives it.
        case piece(BrowserLayoutComponentSlot)
        /// A row's More menu row for a folded piece.
        case foldedItem(BrowserLayoutFoldedPiece)
        /// Its mark across a row of a preset's picture.
        case rowMark
        /// Its mark down a wide side of a preset's picture.
        case columnMark
    }

    // MARK: - Variables

    private let role: BrowserLayoutRole
    private let aspect: Aspect

    // MARK: - Initializers

    /// The renderer of the role of the piece `slot` holds, drawing it.
    init(slot: BrowserLayoutComponentSlot) {
        self.init(slot.piece.kind, .piece(slot))
    }

    /// The renderer of `kind`'s role, drawing `aspect`.
    init(_ kind: LayoutPieceKind, _ aspect: Aspect) {
        role = BrowserLayoutRole(kind.role)
        self.aspect = aspect
    }

    // MARK: - Actions - Presentation

    var body: some View {
        // Each role draws through its renderer's own type, so SwiftUI keeps
        // each renderer's view as it is.
        switch role {
        case .windowControls: drawn(by: BrowserLayoutWindowButtonsRenderer.self)
        case .command: drawn(by: BrowserLayoutCommandRenderer.self)
        case .addressField: drawn(by: BrowserLayoutAddressFieldRenderer.self)
        case .pinnedTiles: drawn(by: BrowserLayoutPinnedTabsRenderer.self)
        case .pinnedCells: drawn(by: BrowserLayoutPinnedExtensionsRenderer.self)
        case .tabList: drawn(by: BrowserLayoutOpenTabsRenderer.self)
        case .spaceSwitcher: drawn(by: BrowserLayoutSpaceSwitcherRenderer.self)
        case .spaceSelector: drawn(by: BrowserLayoutSpaceSelectorRenderer.self)
        case .widgetDeck: drawn(by: BrowserLayoutWidgetsRenderer.self)
        case .emptyRoom: drawn(by: BrowserLayoutFlexibleSpaceRenderer.self)
        }
    }

    /// The aspect `renderer` draws.
    @ViewBuilder private func drawn<Renderer: BrowserLayoutComponentRenderer>(by renderer: Renderer.Type)
        -> some View
    {
        switch aspect {
        case .piece(let slot): Renderer(slot: slot)
        case .foldedItem(let folded): Renderer.foldedItem(folded)
        case .rowMark: Renderer.rowMark()
        case .columnMark: Renderer.columnMark()
        }
    }
}

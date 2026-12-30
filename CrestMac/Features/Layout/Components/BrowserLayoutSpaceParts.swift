import SwiftUI

/// What a customized side shows in the Space's page, in order: the Space's
/// own pieces and whatever stands among them. Nil keeps today's sidebar.
struct BrowserLayoutSpaceParts {
    // MARK: - Variables

    /// The Space's own pieces and what stands among them.
    let items: [LayoutItem]
    /// The side the items stand in, which draws what stands among the
    /// Space's own pieces.
    let side: BrowserLayoutPlan.Side?
    /// What the items among the Space's pieces draw from.
    let context: BrowserLayoutPieceContext
    /// Whether the page is the layout editor's picture of a piece, which
    /// takes no input of its own.
    let isPicture: Bool
    /// Whether the page stands right under a row's band, which keeps the
    /// room above the pinned tabs itself.
    let followsBand: Bool

    // MARK: - Initializers

    /// The parts of `side`, or only `items` of it, as the editor pictures
    /// one piece.
    @MainActor init(side: BrowserLayoutPlan.Side, context: BrowserLayoutPieceContext, followsBand: Bool) {
        self.side = side
        self.context = context
        self.followsBand = followsBand
        items = side.spaceItems
        isPicture = false
    }

    /// The parts of `piece` alone, in the window or, as `isPicture` says,
    /// in the editor's picture of it.
    init(alone piece: LayoutPiece, context: BrowserLayoutPieceContext, isPicture: Bool) {
        side = nil
        self.context = context
        items = [.layoutPiece(piece)]
        self.isPicture = isPicture
        followsBand = false
    }

    // MARK: - Actions - Reading

    @MainActor func shows(_ kind: LayoutPieceKind) -> Bool {
        items.contains { spacePiece($0)?.kind == kind }
    }

    /// Whether the side's own address field turns into the Library's search
    /// while the Library is open there, so the Library brings none of its
    /// own: where the field stands in the same wide side.
    @MainActor var fieldSearches: Bool {
        guard let side, !side.isRail else { return false }
        return side.region.items.contains { item in
            BrowserLayoutPlan.pieces(in: item).contains { $0.kind == .addressField }
        }
    }

    /// The Space's own piece `item` is, or nil for anything else.
    @MainActor func spacePiece(_ item: LayoutItem) -> LayoutPiece? {
        BrowserLayoutPlan.piece(item).flatMap { $0.kind.isPerSpace ? $0 : nil }
    }

    /// Whether anything of the parts grows down the side into what it has
    /// left.
    @MainActor var growsDown: Bool {
        items.compactMap(BrowserLayoutPlan.piece).contains(where: \.growsDownSide)
    }

    /// The items in lines across a side `columns` columns wide; each a line
    /// of its own where they picture one piece alone.
    @MainActor func lines(columns: Int) -> [BrowserLayoutLine] {
        guard side != nil else {
            return BrowserLayoutPlan.placed(items).map {
                BrowserLayoutLine(places: [.init(item: $0.item, id: $0.id, first: 0, columns: columns)])
            }
        }
        return BrowserLayoutLine.lines(
            of: items, columns: columns, inRail: side?.isRail ?? false, core: context.model.browser.core)
    }
}

extension EnvironmentValues {
    @Entry var browserLayoutSpaceParts: BrowserLayoutSpaceParts?
    /// Whether what draws here is the layout editor's picture of a piece,
    /// which stands for it and answers no pointer.
    @Entry var browserLayoutIsPicture = false
    /// The piece the layout editor carries and the buttons it is, which a
    /// field they were carried out of or into leaves a gap for.
    @Entry var browserLayoutCarried: Set<UUID> = []
}

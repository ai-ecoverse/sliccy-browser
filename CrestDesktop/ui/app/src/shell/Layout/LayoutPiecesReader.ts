import { type LayoutItemVisitor, type LayoutPiece, type LayoutRow, visitLayoutItem } from "@crest/contracts";

/** Reads the pieces an item holds. */
export class LayoutPiecesReader implements LayoutItemVisitor<readonly LayoutPiece[]> {
    // #region Actions - Reading

    public layoutKeptItem(): readonly LayoutPiece[] {
        return [];
    }

    public layoutPiece(piece: LayoutPiece): readonly LayoutPiece[] {
        return [piece];
    }

    public layoutRow(row: LayoutRow): readonly LayoutPiece[] {
        return row.items.flatMap((item) => visitLayoutItem(item, this));
    }

    // #endregion
}

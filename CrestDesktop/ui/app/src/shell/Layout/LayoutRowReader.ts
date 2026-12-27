import type { LayoutItemVisitor, LayoutRow } from "@crest/contracts";

/** Reads the row an item is, if it is one. */
export class LayoutRowReader implements LayoutItemVisitor<LayoutRow | null> {
    // #region Actions - Reading

    public layoutKeptItem(): null {
        return null;
    }

    public layoutPiece(): null {
        return null;
    }

    public layoutRow(row: LayoutRow): LayoutRow {
        return row;
    }

    // #endregion
}

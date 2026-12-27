import type { LayoutCorner, LayoutEdge } from "@crest/contracts";

/** What the editor has picked, as the Mac's `BrowserLayoutEditorSession.Selection`: a piece, a side or bar, or a corner. */
export class LayoutSelection {
    // #region Variables

    /** The piece picked, or null while a side, a bar or a corner is. */
    public readonly pieceId: string | null;

    /** The side or bar picked, or null. */
    public readonly edge: LayoutEdge | null;

    /** The corner picked, or null. */
    public readonly corner: LayoutCorner | null;

    // #endregion

    // #region Constructors

    private constructor(pieceId: string | null, edge: LayoutEdge | null, corner: LayoutCorner | null) {
        this.pieceId = pieceId;
        this.edge = edge;
        this.corner = corner;
    }

    // #endregion

    // #region Actions - Picking

    public static piece(id: string): LayoutSelection {
        return new LayoutSelection(id, null, null);
    }

    public static region(edge: LayoutEdge): LayoutSelection {
        return new LayoutSelection(null, edge, null);
    }

    public static atCorner(corner: LayoutCorner): LayoutSelection {
        return new LayoutSelection(null, null, corner);
    }

    // #endregion
}

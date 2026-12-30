import type { LayoutPiece, StandingPiece } from "@crest/contracts";

import { LayoutEditorText } from "./LayoutEditorText";
import { LayoutPieceUnits } from "./LayoutPieceUnits";

/** How large the picked piece stands, as its size chip says it (`BrowserLayoutEditorSizeChip`). */
export class LayoutPieceReadout {
    // #region Variables

    /** Its size in words, or nothing where it has only one. */
    public readonly text: string | null;

    // #endregion

    // #region Constructors

    public constructor(piece: LayoutPiece, stood: StandingPiece) {
        const { form, lines, resizing } = stood;
        const { leastColumns, mostColumns, span } = resizing;
        const { units } = new LayoutPieceUnits(stood);
        const crosses = !form.isAcross && leastColumns !== null && (mostColumns ?? 0) > leastColumns;
        const counts = span !== null && span.maximum > span.minimum && !(span.grows && piece.grows);
        const byRows = form.isAcross && lines > 1 && counts;
        const columns = byRows ? units : crosses ? stood.columns : null;
        const down = byRows ? lines : units;
        const along = LayoutEditorText.count(units, form.isAcross ? "column" : "row");
        const across = columns !== null ? LayoutEditorText.count(columns, "column") : null;
        const both = counts && columns !== null ? `${columns} × ${down}` : null;
        this.text = both ?? (counts ? along : across);
    }

    // #endregion
}

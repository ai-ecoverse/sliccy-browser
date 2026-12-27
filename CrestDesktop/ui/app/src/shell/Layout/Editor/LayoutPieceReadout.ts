import type { LayoutPiece, StandingPiece } from "@crest/contracts";

import { LayoutEditorText } from "./LayoutEditorText";

/** How large the picked piece stands, as its size chip says it. */
export class LayoutPieceReadout {
    // #region Variables

    /** Its size in words, or nothing where it has only one. */
    public readonly text: string | null;

    // #endregion

    // #region Constructors

    public constructor(piece: LayoutPiece, stood: StandingPiece) {
        const { form, resizing } = stood;
        const { leastColumns, mostColumns, span } = resizing;
        const crosses = !form.isAcross && leastColumns !== null && (mostColumns ?? 0) > leastColumns;
        const length = form.isAcross ? stood.frame.width : stood.frame.height;
        const units = Math.max(1, Math.round((length - resizing.margin + resizing.gap) / resizing.pitch));
        const runs = span !== null && (span.maximum > span.minimum || span.grows);
        const across = crosses ? LayoutEditorText.count(stood.columns, "column") : null;
        const along = LayoutEditorText.count(units, form.isAcross ? "column" : "row");
        const down = runs ? (piece.grows ? "Grows" : along) : null;
        this.text =
            across && down && !piece.grows
                ? `${stood.columns} × ${units}`
                : [across, down].filter(Boolean).join(" · ") || null;
    }

    // #endregion
}

import type { StandingPiece } from "@crest/contracts";

import { LayoutPieceUnits } from "./LayoutPieceUnits";

/** The room a piece is pictured in: how wide it stands, and the cells across and down that hold what it shows. */
export class LayoutFaceRoom {
    // #region Variables

    public readonly width: number;
    public readonly across: number;
    public readonly down: number;

    /** The room between two cells across. */
    public readonly gap: number;

    /** How many places it has for what it shows. */
    public get cells(): number {
        return this.across * this.down;
    }

    // #endregion

    // #region Constructors

    private constructor(width: number, across: number, down: number, gap: number) {
        this.width = width;
        this.across = across;
        this.down = down;
        this.gap = gap;
    }

    // #endregion

    // #region Actions - Measuring

    /** The room of the piece that stands at `stood`. */
    public static of(stood: StandingPiece): LayoutFaceRoom {
        const { form, frame, grid, lines } = stood;
        const { units } = new LayoutPieceUnits(stood);
        const isAcross = form.isAcross;
        return new LayoutFaceRoom(
            frame.width,
            isAcross
                ? Math.max(1, Math.round((frame.width + grid.gap) / (grid.column + grid.gap)))
                : Math.max(1, stood.columns),
            isAcross ? Math.max(1, lines) : units,
            isAcross ? grid.gap : 0,
        );
    }

    /** The room of a piece as it starts down a side `width` wide, over `columns` and as many `rows`. */
    public static starting(width: number, columns: number, rows: number): LayoutFaceRoom {
        return new LayoutFaceRoom(width, columns, rows, 0);
    }

    // #endregion
}

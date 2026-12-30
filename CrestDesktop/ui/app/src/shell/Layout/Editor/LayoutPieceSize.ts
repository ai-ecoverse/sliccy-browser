import type { LayoutFrame, LayoutPiece, StandingPiece } from "@crest/contracts";

// #region Types

/** How large a piece stands, as the layout keeps it. */
interface PieceSize {
    readonly units: number | null;
    readonly grows: boolean;
    readonly breadth: number;
    readonly lead: number;
}

// #endregion

/** The size a piece takes as its frame is dragged, by what the core says of it where it stands (`LayoutResizing`). */
export class LayoutPieceSize {
    // #region Variables

    private readonly piece: LayoutPiece;
    private readonly stood: StandingPiece;

    /** The size the piece has, its run left as the layout keeps it. */
    public get standing(): PieceSize {
        const { breadth, grows, lead } = this.piece;
        return { units: null, grows, breadth, lead };
    }

    // #endregion

    // #region Constructors

    /** Sizes `piece`, which stood as `stood` when its grabber was pressed. */
    public constructor(piece: LayoutPiece, stood: StandingPiece) {
        this.piece = piece;
        this.stood = stood;
    }

    // #endregion

    // #region Actions - Sizing

    /** How far `frame` runs. */
    public length(frame: LayoutFrame): number {
        return this.stood.form.isAcross ? frame.width : frame.height;
    }

    /** The units nearest how far `frame` runs. Past its largest, or as far as its room goes, a piece that can grows. */
    public along(frame: LayoutFrame): Pick<PieceSize, "units" | "grows"> {
        const { reach, resizing } = this.stood;
        const { gap, margin, pitch, span } = resizing;
        const length = this.length(frame);
        const units = (length - margin + gap) / pitch;
        const least = span?.minimum ?? 1;
        const most = span?.maximum ?? least;
        const fills = length >= this.length(reach) - pitch / 2;
        return {
            units: Math.min(Math.max(Math.round(units), least), most),
            grows: (span?.grows ?? false) && (fills || units > most + 0.5),
        };
    }

    /** Whether `frame` is smaller than the piece goes, along its run where `runs` and across the side's columns where `crosses`. */
    public isPastLeast(frame: LayoutFrame, runs: boolean, crosses: boolean): boolean {
        const { grid, resizing } = this.stood;
        const { gap, leastColumns, margin, pitch, span } = resizing;
        const units = (this.length(frame) - margin + gap) / pitch;
        const columns = (frame.width + grid.gap) / (grid.column + grid.gap);
        return (runs && units < (span?.minimum ?? 1) - 0.5) || (crosses && columns < (leastColumns ?? 1) - 0.5);
    }

    /** The columns nearest those `frame` stands over, the edge not dragged staying where it is. */
    public across(frame: LayoutFrame, leads: boolean): Pick<PieceSize, "breadth" | "lead"> {
        const { stood } = this;
        const { column, gap } = stood.grid;
        const { earliestColumn, leastColumns, mostColumns } = stood.resizing;
        const reached = Math.round((frame.width + gap) / (column + gap));
        const breadth = Math.min(Math.max(reached, leastColumns ?? 1), mostColumns ?? reached);
        if (!leads) return { breadth, lead: this.piece.lead };
        const end = stood.firstColumn + stood.columns;
        const first = Math.max(end - breadth, earliestColumn ?? 0);
        return { breadth: end - first, lead: first };
    }

    // #endregion
}

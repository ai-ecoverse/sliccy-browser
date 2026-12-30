import type { LayoutFrame, StandingPiece } from "@crest/contracts";

/** A side or corner of the picked piece that a grabber stands on, and which of its edges the grabber moves. */
export class LayoutPieceSide {
    // #region Static Variables

    public static readonly left = new LayoutPieceSide("left", -1, 0);
    public static readonly right = new LayoutPieceSide("right", 1, 0);
    public static readonly bottom = new LayoutPieceSide("bottom", 0, 1);
    public static readonly bottomLeft = new LayoutPieceSide("bottom-left", -1, 1);
    public static readonly bottomRight = new LayoutPieceSide("bottom-right", 1, 1);

    public static readonly all: readonly LayoutPieceSide[] = [
        LayoutPieceSide.left,
        LayoutPieceSide.right,
        LayoutPieceSide.bottom,
        LayoutPieceSide.bottomLeft,
        LayoutPieceSide.bottomRight,
    ];

    // #endregion

    // #region Variables

    /** The class its style goes by. */
    public readonly name: string;

    /** Whether it moves the piece's left edge, minus one, or its right, one, or neither. */
    private readonly x: number;

    /** Whether it moves the piece's bottom edge. */
    private readonly y: number;

    /** Whether it stands on a corner, and moves two edges. */
    public get isCorner(): boolean {
        return this.x !== 0 && this.y !== 0;
    }

    /** Whether it moves the edge the piece starts at. */
    public get leads(): boolean {
        return this.x < 0;
    }

    // #endregion

    // #region Constructors

    private constructor(name: string, x: number, y: number) {
        this.name = name;
        this.x = x;
        this.y = y;
    }

    // #endregion

    // #region Actions - Reading

    /** The sides that size `piece` where it stands, growing where `grows`. */
    public static of(piece: StandingPiece, grows: boolean): readonly LayoutPieceSide[] {
        return LayoutPieceSide.all.filter((side) => side.sizes(piece, grows));
    }

    /** Whether it changes how far `piece` runs. */
    public runs(piece: StandingPiece): boolean {
        if (!piece.resizing.span) return false;
        return piece.form.isAcross ? this.x > 0 && this.y === 0 : this.y > 0;
    }

    /** Whether it changes the columns `piece` stands over, down a wide side. */
    public crosses(piece: StandingPiece): boolean {
        const { leastColumns, mostColumns } = piece.resizing;
        return this.x !== 0 && !piece.form.isAcross && leastColumns !== null && (mostColumns ?? 0) > leastColumns;
    }

    /** `frame` with the edges it moves `x` further right and `y` further down. */
    public dragged(frame: LayoutFrame, x: number, y: number): LayoutFrame {
        const left = this.leads ? x : 0;
        return {
            x: frame.x + left,
            y: frame.y,
            width: frame.width - left + (this.x > 0 ? x : 0),
            height: frame.height + this.y * y,
        };
    }

    private sizes(piece: StandingPiece, grows: boolean): boolean {
        // A piece that grows down a side takes its height from its share of the room, which the line between two such pieces sets.
        if (this.y > 0 && grows && !piece.form.isAcross) return false;
        return this.isCorner ? this.runs(piece) && this.crosses(piece) : this.runs(piece) || this.crosses(piece);
    }

    // #endregion
}

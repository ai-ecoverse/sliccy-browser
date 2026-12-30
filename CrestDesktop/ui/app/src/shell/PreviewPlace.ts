/** Where the row a preview shows stands: down a side, whose card opens beside it, or in a bar, whose card opens below or above it. */
export class PreviewPlace {
    // #region Static Variables

    /** What lays its rows across the window. */
    private static readonly bars = ".title-bar, .bottom-bar, .layout-corner";

    /** What stands its rows down one of the window's sides. */
    private static readonly sides = ".far-side, .sidebar:not(.pins-place)";

    // #endregion

    // #region Variables

    /** The row, in the window. */
    public readonly row: DOMRect;

    /** Whether the row stands in a bar. */
    public readonly isInBar: boolean;

    /** Whether a card beside the row opens to its right. */
    public readonly opensTrailing: boolean;

    /** The side's edge a card beside the row leans on. */
    public readonly edge: number;

    // #endregion

    // #region Constructors

    /** Reads where `row` stands as its card shows. */
    public constructor(row: HTMLElement) {
        this.row = row.getBoundingClientRect();
        this.isInBar = row.closest(PreviewPlace.bars) !== null;
        const side = row.closest(PreviewPlace.sides)?.getBoundingClientRect() ?? this.row;
        this.opensTrailing = side.left + side.right < window.innerWidth;
        this.edge = this.opensTrailing ? side.right : side.left;
    }

    // #endregion

    // #region Actions - Placing

    /** Where a card starts across the window, `width` wide and `gap` from what it opens by. */
    public left(width: number, gap: number, edge = this.edge): number {
        if (this.isInBar) return (this.row.left + this.row.right - width) / 2;
        return this.opensTrailing ? edge + gap : edge - width - gap;
    }

    /** Where a card `height` tall starts down the window: `rise` above a side's row, or `gap` past a bar's. */
    public top(height: number, gap: number, rise: number): number {
        if (!this.isInBar) return this.row.top - rise;
        return this.fitsBelow(height, gap) ? this.row.bottom + gap : this.row.top - gap - height;
    }

    /** The point of a card at `left` and `top` nearest its row, which it grows from. */
    public origin(left: number, top: number, width: number, height: number, gap: number): string {
        if (this.isInBar) {
            const middle = Math.max(0, Math.min((this.row.left + this.row.right) / 2 - left, width));
            return `${middle}px ${this.fitsBelow(height, gap) ? "0%" : "100%"}`;
        }
        const middle = Math.max(0, Math.min((this.row.top + this.row.bottom) / 2 - top, height));
        return `${this.opensTrailing ? "0%" : "100%"} ${middle}px`;
    }

    /** Whether `at` lies between where the pointer left the row, `from`, and the near edge of `card`. */
    public aims(from: { x: number; y: number }, at: { x: number; y: number }, card: DOMRect): boolean {
        return this.isInBar
            ? PreviewPlace.crosses(from.y, at.y, card.top, card.bottom, from.x, at.x, card.left, card.right)
            : PreviewPlace.crosses(from.x, at.x, card.left, card.right, from.y, at.y, card.top, card.bottom);
    }

    // #endregion

    // #region Actions - Reading

    private fitsBelow(height: number, gap: number): boolean {
        return this.row.bottom + 2 * gap + height <= window.innerHeight;
    }

    /** Whether a point is in the triangle from where the pointer left to a card's near edge, `start` to `end` away and `low` to `high` across. */
    private static crosses(
        from: number,
        at: number,
        start: number,
        end: number,
        across: number,
        atAcross: number,
        low: number,
        high: number,
    ): boolean {
        const progress = (at - from) / ((from > end ? end : start) - from);
        if (!(progress > 0 && progress < 1)) return false;
        const offset = atAcross - across;
        return offset >= (low - across) * progress && offset <= (high - across) * progress;
    }

    // #endregion
}

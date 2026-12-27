/** How far a pointer moves with the button down before its press is a drag, so a sloppy click stays a click. */
export class LiftDistance {
    // #region Variables

    private readonly points: number;
    private readonly downShare: number;

    // #endregion

    // #region Constructors

    private constructor(points: number, downShare: number) {
        this.points = points;
        this.downShare = downShare;
    }

    // #endregion

    // #region Actions - Distances

    /** `points` in any direction. */
    public static around(points: number): LiftDistance {
        return new LiftDistance(points, 1);
    }

    /** `points` to either side, for what moves only along a row: moving up or down never lifts it. */
    public static across(points: number): LiftDistance {
        return new LiftDistance(points, 0);
    }

    // #endregion

    // #region Actions - Measuring

    /** Whether a pointer that moved `x` to the side and `y` down has gone far enough. */
    public isCovered(x: number, y: number): boolean {
        return Math.hypot(x, y * this.downShare) >= this.points;
    }

    // #endregion
}

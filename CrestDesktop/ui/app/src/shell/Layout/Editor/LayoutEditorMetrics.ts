import { type LayoutGripFacts, LayoutPieceKind } from "@crest/contracts";

/** The editor's own sizes, as the Mac's `BrowserLayoutEditorMetrics`, in pixels. */
export class LayoutEditorMetrics {
    // #region Static Variables

    /** How far in from its frame a piece draws its plate, and how far past the plate its ring runs. */
    public static readonly plateInset = 1;
    public static readonly ringGap = 3;
    public static readonly ringWidth = 2;

    /** The grabbers on a picked piece and on the window's edges: how thick, how long, and how far round each a press takes it. */
    public static readonly grabberThickness = 6;
    public static readonly grabberLength = 24;
    public static readonly grabberReach = 6;
    public static readonly handleLength = 64;
    public static readonly handleDepth = 16;
    public static readonly cornerHandle = 28;

    /** The badge that takes a piece out, and how far past the piece's corner it reaches. */
    public static readonly badge = 18;
    public static readonly badgeReach = 11;

    /** How far a size chip stands from its piece, and from an edge that carries a grabber. */
    public static readonly chipGap = 8;
    public static readonly chipClearance = 3.5 + LayoutEditorMetrics.chipGap;

    /** How far in from a side's edges its pieces stand. */
    public static readonly sideInset = LayoutPieceKind.sideInsetPoints;

    /** The largest a carried piece draws. */
    public static readonly carriedWidth = 220;
    public static readonly carriedHeight = 120;

    /** What the core needs to stand a group's grip clear of the rest. */
    public static readonly grip: LayoutGripFacts = {
        ringLine: LayoutEditorMetrics.ringGap + LayoutEditorMetrics.ringWidth / 2 - LayoutEditorMetrics.plateInset,
        thickness: LayoutEditorMetrics.grabberThickness,
        length: LayoutEditorMetrics.grabberLength,
        least: 10,
        reach: 4,
        clearance: 2,
        plateInset: LayoutEditorMetrics.plateInset,
        grabberReach: LayoutEditorMetrics.grabberReach,
        handleLength: LayoutEditorMetrics.handleLength,
        handleDepth: LayoutEditorMetrics.handleDepth,
        cornerHandle: LayoutEditorMetrics.cornerHandle,
        badge: LayoutEditorMetrics.badge,
        badgeReach: LayoutEditorMetrics.badgeReach,
    };

    // #endregion
}

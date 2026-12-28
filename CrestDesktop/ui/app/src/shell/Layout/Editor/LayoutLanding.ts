import {
    type LayoutGroupTarget,
    type LayoutTarget,
    type LayoutTargetVisitor,
    visitLayoutTarget,
} from "@crest/contracts";

/** What the editor needs to know of where a carried piece would land: the group it would join, or that it would go. */
export class LayoutLanding implements LayoutTargetVisitor<LayoutLanding> {
    // #region Static Variables

    /** A place of its own in the layout. */
    private static readonly placed = new LayoutLanding(null, false);

    /** The tray, which takes a piece out of the layout. */
    private static readonly out = new LayoutLanding(null, true);

    // #endregion

    // #region Variables

    /** The group the piece would join, or null. */
    public readonly groupId: string | null;

    /** Whether the piece would leave the layout. */
    public readonly removes: boolean;

    // #endregion

    // #region Constructors

    private constructor(groupId: string | null, removes: boolean) {
        this.groupId = groupId;
        this.removes = removes;
    }

    // #endregion

    // #region Actions - Reading

    /** What landing at `target` does. */
    public static at(target: LayoutTarget): LayoutLanding {
        return visitLayoutTarget(target, LayoutLanding.placed);
    }

    public layoutGroupTarget(target: LayoutGroupTarget): LayoutLanding {
        return new LayoutLanding(target.pieceId, false);
    }

    public layoutTrayTarget(): LayoutLanding {
        return LayoutLanding.out;
    }

    public layoutColumnTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    public layoutCornerHandleTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    public layoutCornerTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    public layoutFieldTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    public layoutLineTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    public layoutNewRowTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    public layoutOpenEdgeTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    public layoutRowTarget(): LayoutLanding {
        return LayoutLanding.placed;
    }

    // #endregion
}

import { DesignRadius, DesignSpacing } from "@crest/contracts";

// #region Types

/** The arrow's CSS offset and orientation on the popover. */
export interface PopoverArrow {
    readonly left: string;
    readonly top?: string;
    readonly bottom?: string;
    readonly transform?: string;
    readonly origin: string;
    readonly corners: PopoverCorners;
}

/** The panel's corner radii the arrow narrows; a corner left out keeps its own. */
export interface PopoverCorners {
    readonly topLeft?: string;
    readonly topRight?: string;
    readonly bottomLeft?: string;
    readonly bottomRight?: string;
}

/** A placed popover, with an arrow when it hangs from an anchor. */
export interface PopoverPlacement {
    readonly left: number;
    readonly top: number;
    readonly side?: PopoverSide;
    readonly along?: number;
}

/** Measurements shared when trying the sides of a hanging popover. */
export interface PopoverRoom {
    readonly anchor: DOMRect;
    readonly width: number;
    readonly height: number;
    readonly left: number;
    readonly top: number;
    readonly arrowX: number;
    readonly arrowY: number;
    readonly windowWidth: number;
    readonly windowHeight: number;
}

// #endregion

/** A popover edge that can face its anchor, with its own placement and arrow orientation. */
export class PopoverSide {
    // #region Static Variables

    /** How wide the arrow graphic is. */
    public static readonly arrowWidth = 28;

    /** How far the arrow stands the panel from its anchor. */
    public static readonly reach = 13;

    /** The minimum spacing between the popover and the window's edge. */
    public static readonly margin = DesignSpacing.small.points;

    /** The panel sits under the anchor. */
    public static readonly below = new PopoverSide(true, true, undefined);

    /** The panel sits above the anchor. */
    public static readonly above = new PopoverSide(true, false, "rotate(180deg)");

    /** The panel sits to the anchor's right. */
    public static readonly after = new PopoverSide(false, true, "rotate(-90deg)");

    /** The panel sits to the anchor's left. */
    public static readonly before = new PopoverSide(false, false, "rotate(90deg)");

    /** The order a popover tries its edges, as NSPopover does. */
    public static readonly all = [PopoverSide.below, PopoverSide.above, PopoverSide.after, PopoverSide.before];

    // #endregion

    // #region Variables

    private readonly vertical: boolean;
    private readonly forward: boolean;
    private readonly rotation: string | undefined;

    // #endregion

    // #region Constructors

    private constructor(vertical: boolean, forward: boolean, rotation: string | undefined) {
        this.vertical = vertical;
        this.forward = forward;
        this.rotation = rotation;
    }

    // #endregion

    // #region Actions - Placement

    /** Returns the panel position and arrow offset when the panel fits on this side. */
    public fit(room: PopoverRoom): PopoverPlacement | null {
        const { anchor, width, height, left, top, arrowX, arrowY, windowWidth, windowHeight } = room;
        const { reach, margin } = PopoverSide;
        const leading = this.vertical ? anchor.top : anchor.left;
        const trailing = this.vertical ? anchor.bottom : anchor.right;
        const size = this.vertical ? height : width;
        const extent = this.vertical ? windowHeight : windowWidth;
        const position = this.forward ? trailing + reach : leading - reach - size;
        if (this.forward ? position + size > extent - margin : position < margin) return null;
        return this.vertical
            ? { left, top: position, side: this, along: arrowX }
            : { left: position, top, side: this, along: arrowY };
    }

    /** Returns where the arrow rests, where the panel grows from and the corners it narrows. */
    public arrow(along: number, width: number, height: number): PopoverArrow {
        const half = PopoverSide.arrowWidth / 2;
        const originEdge = this.forward ? "-10px" : "calc(100% + 10px)";
        const corners = this.corners(along - half, (this.vertical ? width : height) - along - half);
        if (this.vertical) {
            return {
                left: `${along - half}px`,
                top: this.forward ? "-10.5px" : undefined,
                bottom: this.forward ? undefined : "-10.5px",
                transform: this.rotation,
                origin: `${along}px ${originEdge}`,
                corners,
            };
        }
        return {
            left: `${(this.forward ? -5 : width + 5) - half}px`,
            top: `${along - 5.5}px`,
            transform: this.rotation,
            origin: `${originEdge} ${along}px`,
            corners,
        };
    }

    /**
     * Rounds the corners at either end of the arrow's edge no further than the arrow's feet, so an arrow
     * that comes into a corner runs into the panel's side, as the Mac's popover does near a screen edge.
     */
    private corners(start: number, end: number): PopoverCorners {
        const first = PopoverSide.corner(start);
        const last = PopoverSide.corner(end);
        if (this.vertical) {
            return this.forward ? { topLeft: first, topRight: last } : { bottomLeft: first, bottomRight: last };
        }
        return this.forward ? { topLeft: first, bottomLeft: last } : { topRight: first, bottomRight: last };
    }

    private static corner(foot: number): string | undefined {
        return foot < DesignRadius.card.points ? `${Math.max(foot, 0)}px` : undefined;
    }

    // #endregion
}

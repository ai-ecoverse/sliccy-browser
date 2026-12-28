import type { LayoutEdge } from "@crest/contracts";
import { type LayoutEdgePlacement, type LayoutRegion } from "@crest/contracts";

import { LayoutItems } from "../LayoutItems";
import { LayoutEditorText } from "./LayoutEditorText";

/** A side or bar the layout opens, as the editor draws and reads it out. */
export class LayoutEditorRegion {
    // #region Variables

    public readonly region: LayoutRegion;
    public readonly placed: LayoutEdgePlacement;

    public get edge(): LayoutEdge {
        return this.placed.edge;
    }

    /** How many of its rows hold pieces, which a bar keeps. */
    public get filledRows(): number {
        return Math.max(1, this.region.items.filter((item) => LayoutItems.pieces([item]).length > 0).length);
    }

    /** How large it stands, in words. */
    public get readout(): string {
        const { edge, placed, region } = this;
        if (!edge.isSide) return LayoutEditorText.count(region.extent, "row");
        if (placed.form.isRail) return "Rail";
        return `${Math.round(placed.depth)} pt · ${LayoutEditorText.count(placed.grid.count, "column")}`;
    }

    /** What its handle says while it is dragged. */
    public get size(): string {
        const { edge, placed, region } = this;
        return edge.isSide
            ? LayoutEditorText.count(placed.grid.count, "column")
            : LayoutEditorText.count(region.extent, "row");
    }

    /** The middle of the edge it shares with the page, where its handle stands. */
    public get joint(): { x: number; y: number } {
        const { x, y, width, height } = this.placed.frame;
        const { inward } = this.edge;
        return { x: x + (width / 2) * (1 + inward.x), y: y + (height / 2) * (1 + inward.y) };
    }

    // #endregion

    // #region Constructors

    public constructor(region: LayoutRegion, placed: LayoutEdgePlacement) {
        this.region = region;
        this.placed = placed;
    }

    // #endregion
}

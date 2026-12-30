import type { LayoutEdge, LayoutEdgePlacement, LayoutFrame, LayoutRegion } from "@crest/contracts";

import { LayoutItems } from "../LayoutItems";
import { LayoutEditorText } from "./LayoutEditorText";

/**
 * A side or bar the layout opens, as the editor draws and reads it out, or
 * the title bar, which keeps the window's top for its own buttons and stands
 * there with no rows until a piece lands on it.
 */
export class LayoutEditorRegion {
    // #region Variables

    public readonly region: LayoutRegion;
    public readonly frame: LayoutFrame;

    /** How it stands with what it holds, or null for a title bar without rows. */
    private readonly placed: LayoutEdgePlacement | null;

    public get edge(): LayoutEdge {
        return this.region.edge;
    }

    /** Whether it is a title bar without rows, whose size is the window's own. */
    public get isTitleBar(): boolean {
        return this.placed === null;
    }

    /** How many of its rows hold pieces, which a bar keeps. */
    public get filledRows(): number {
        return Math.max(1, this.region.items.filter((item) => LayoutItems.pieces([item]).length > 0).length);
    }

    /** How large it stands, in words. */
    public get readout(): string {
        const { edge, placed, region } = this;
        if (!placed) return LayoutEditorText.titleBar;
        if (!edge.isSide) return LayoutEditorText.count(region.extent, "row");
        if (placed.form.isRail) return "Rail";
        return `${Math.round(placed.depth)} pt · ${LayoutEditorText.count(placed.grid.count, "column")}`;
    }

    /** What its handle says while it is dragged. */
    public get size(): string {
        const { edge, placed, region } = this;
        if (!placed) return LayoutEditorText.titleBar;
        return edge.isSide
            ? LayoutEditorText.count(placed.grid.count, "column")
            : LayoutEditorText.count(region.extent, "row");
    }

    /** The middle of the edge it shares with the page, where its handle stands. */
    public get joint(): { x: number; y: number } {
        const { x, y, width, height } = this.frame;
        const { inward } = this.edge;
        return { x: x + (width / 2) * (1 + inward.x), y: y + (height / 2) * (1 + inward.y) };
    }

    // #endregion

    // #region Constructors

    private constructor(region: LayoutRegion, frame: LayoutFrame, placed: LayoutEdgePlacement | null) {
        this.region = region;
        this.frame = frame;
        this.placed = placed;
    }

    // #endregion

    // #region Actions - Making

    /** The open `region` as it stands at `placed`. */
    public static open(region: LayoutRegion, placed: LayoutEdgePlacement): LayoutEditorRegion {
        return new LayoutEditorRegion(region, placed.frame, placed);
    }

    /** The title bar over `frame`, which hides as the closed top `region` says. */
    public static titleBar(region: LayoutRegion, frame: LayoutFrame): LayoutEditorRegion {
        return new LayoutEditorRegion(region, frame, null);
    }

    // #endregion
}

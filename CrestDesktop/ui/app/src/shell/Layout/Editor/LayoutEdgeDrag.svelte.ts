import {
    LayoutEdge,
    type LayoutEdgeStop,
    type LayoutEdgeStops,
    type LayoutEdit,
    type LayoutStretch,
    MeasureEdgeStops,
    OpenLayoutEdge,
    SetLayoutBarRows,
    SetLayoutSideWidth,
} from "@crest/contracts";

import { LiftDistance } from "../../../core/LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "../../../core/PointerDrag.svelte";
import { SidebarLayout } from "../../SidebarLayout";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";

/**
 * Drags an edge of the window in the editor, as the Mac's
 * `BrowserLayoutEdgeDrag`: a side as wide or a bar as many rows as it is
 * pulled, or a closed edge open. It follows the pointer, what stands along it
 * lays out at each stop the core gives it, and it settles at the nearest.
 */
export class LayoutEdgeDrag implements PointerDragSource {
    // #region Static Variables

    /** How far a press moves before it drags the edge. */
    private static readonly distance = 3;

    /** How far past where it starts a stop is met, so rounding never holds the edge back. */
    private static readonly tolerance = 0.5;

    /** How deep a closed edge stands under its grip. */
    private static readonly gripDepth = 8;

    // #endregion

    // #region Variables

    public readonly otherButtonPutsBack = true;

    private readonly editor: LayoutEditorSession;
    private readonly drag: PointerDrag;
    private pressed: LayoutEdge | null = null;
    private from = 0;
    private opens = false;
    private start: PointerPlace = { x: 0, y: 0 };
    private measure: Promise<LayoutEdgeStops> | null = null;
    private edge = $state.raw<LayoutEdge | null>(null);
    private reach = $state(0);
    private stops = $state.raw<readonly LayoutEdgeStop[]>([]);

    /** The edge dragged, or null while none is. */
    public get dragged(): LayoutEdge | null {
        return this.edge;
    }

    public get isHeld(): boolean {
        return this.edge !== null;
    }

    /** The last stop the edge has been pulled as far as. */
    public readonly stop: LayoutEdgeStop | null = $derived.by(() => {
        const reached = this.reach + LayoutEdgeDrag.tolerance;
        return this.stops.findLast((stop) => stop.from <= reached) ?? this.stops[0] ?? null;
    });

    /** How deep the edge draws, for the core to stand the window by. */
    public get stretch(): LayoutStretch | null {
        const { edge, reach, stop } = this;
        return edge && stop && { edge, reach, stop: stop.depth };
    }

    // #endregion

    // #region Constructors

    public constructor(editor: LayoutEditorSession) {
        this.editor = editor;
        this.drag = new PointerDrag(this, LiftDistance.around(LayoutEdgeDrag.distance));
    }

    // #endregion

    // #region Actions - Pressing

    /** Takes a press on the handle of `edge`, or on the grip that opens it. */
    public press(event: PointerEvent & { currentTarget: HTMLElement }, edge: LayoutEdge): void {
        if (!this.editor.takesChanges || this.editor.isHolding) return;
        event.stopPropagation();
        this.pressed = edge;
        this.drag.begin(event);
    }

    /** Whether `event` is a click of its own, rather than the end of a drag. */
    public activates(event: UIEvent): boolean {
        return this.drag.activates(event);
    }

    /** Picks the side or bar along `edge`, unless the click ends a drag. */
    public click(event: MouseEvent, edge: LayoutEdge): void {
        if (this.activates(event)) this.editor.pickRegion(edge);
    }

    /** Opens the closed `edge`, unless the click ends a drag. */
    public clickOpening(event: MouseEvent, edge: LayoutEdge): void {
        if (this.activates(event)) this.editor.open(edge);
    }

    /** Puts the edge back where it stood. */
    public cancel(): void {
        this.drag.cancel();
    }

    /** Steps `edge` to the stop after the one it stands at, or before it, for a person who drags nothing. */
    public async step(edge: LayoutEdge, back: boolean): Promise<void> {
        const depth = this.depth(edge);
        const { stops } = await this.measured(edge);
        const index = stops.findIndex((stop) => Math.abs(stop.depth - depth) <= LayoutEdgeDrag.tolerance);
        const near = index < 0 ? stops.indexOf(LayoutEdgeDrag.nearest(stops, depth)) : index;
        const next = stops[near + (back ? -1 : 1)];
        if (next) await this.keep(edge, next, false);
    }

    // #endregion

    // #region Actions - Dragging

    public canLift(): boolean {
        return this.pressed !== null;
    }

    public lift(_pressed: HTMLElement, start: PointerPlace): Element | null {
        const { editor, pressed: edge } = this;
        this.pressed = null;
        if (!edge || !editor.element) return null;
        this.start = start;
        this.opens = !this.isOpen(edge);
        this.from = this.opens ? LayoutEdgeDrag.gripDepth : this.depth(edge);
        this.reach = this.from;
        this.stops = [];
        this.edge = edge;
        this.measure = this.measured(edge);
        void this.measure.then((measured) => {
            if (this.edge !== edge) return;
            this.stops = measured.stops;
            this.settle();
        });
        return editor.element;
    }

    public follow(place: PointerPlace): void {
        const { edge, from, start, stops } = this;
        if (!edge) return;
        const { inward } = edge;
        const growth = (place.x - start.x) * inward.x + (place.y - start.y) * inward.y;
        const least = Math.min(from, stops[0]?.depth ?? from);
        const most = Math.max(from, stops.at(-1)?.depth ?? from);
        this.reach = Math.min(Math.max(from + growth, least), most);
        this.settle();
    }

    /** Settles the edge at the stop nearest where the pointer left it. */
    public async drop(): Promise<void> {
        const { edge, measure, opens } = this;
        if (!edge || !measure) return;
        const { stops } = await measure;
        if (this.edge === edge && stops.length > 0)
            await this.keep(edge, LayoutEdgeDrag.nearest(stops, this.reach), opens);
        this.putBack();
    }

    public putBack(): void {
        this.edge = null;
        this.stops = [];
        this.measure = null;
        this.editor.draft.clear();
    }

    // #endregion

    // #region Actions - Settling

    /** Has what stands along the edge lay out at the stop it has reached. */
    private settle(): void {
        const { edge, editor, stop } = this;
        if (edge && stop && editor.shown) editor.draft.propose(editor.shown, this.edit(edge, stop));
    }

    /**
     * Keeps `edge` at `stop`. A wide sidebar keeps the window's own width,
     * which its edge sets outside the editor too, so the layout says only
     * that it is wide.
     */
    private async keep(edge: LayoutEdge, stop: LayoutEdgeStop, opens: boolean): Promise<void> {
        const { editor } = this;
        const { railMaximumWidth, standardSideWidth } = LayoutEdge;
        if (opens || edge !== editor.sidebar || stop.extent <= railMaximumWidth) {
            await editor.change(this.edit(edge, stop));
            return;
        }
        if (this.extent(edge) <= railMaximumWidth)
            await editor.change(SetLayoutSideWidth({ edge, extent: standardSideWidth }));
        editor.chrome.resizeSidebar(stop.depth);
        editor.chrome.commitSidebarWidth(stop.depth);
    }

    private edit(edge: LayoutEdge, stop: LayoutEdgeStop): LayoutEdit {
        const { extent } = stop;
        if (!edge.isSide) return SetLayoutBarRows({ edge, rows: extent });
        return this.isOpen(edge) || extent <= 0
            ? SetLayoutSideWidth({ edge, extent })
            : OpenLayoutEdge({ edge, extent });
    }

    private static nearest(stops: readonly LayoutEdgeStop[], reach: number): LayoutEdgeStop {
        return stops.reduce((near, stop) =>
            Math.abs(stop.depth - reach) < Math.abs(near.depth - reach) ? stop : near,
        );
    }

    // #endregion

    // #region Actions - Measuring

    /** Where `edge` may settle: a wide sidebar as wide as a window lets it be, any other side as wide as the core does. */
    private measured(edge: LayoutEdge): Promise<LayoutEdgeStops> {
        const { editor } = this;
        const { shown } = editor;
        if (!shown) return Promise.resolve({ stops: [], refused: null, keepers: [] });
        const { minimum, maximum } = SidebarLayout.widths;
        const isSidebar = edge === editor.sidebar;
        return editor.session.core.query(
            MeasureEdgeStops({
                layout: shown,
                edge,
                facts: editor.facts.edit,
                least: isSidebar ? minimum : LayoutEdge.wideMinimumWidth,
                most: isSidebar ? maximum : LayoutEdge.wideMaximumWidth,
            }),
        );
    }

    private depth(edge: LayoutEdge): number {
        return this.editor.standing?.window.edges.find((placed) => placed.edge === edge)?.depth ?? 0;
    }

    private extent(edge: LayoutEdge): number {
        return this.editor.shown?.regions.find((region) => region.edge === edge)?.extent ?? 0;
    }

    private isOpen(edge: LayoutEdge): boolean {
        return this.extent(edge) > 0;
    }

    // #endregion
}

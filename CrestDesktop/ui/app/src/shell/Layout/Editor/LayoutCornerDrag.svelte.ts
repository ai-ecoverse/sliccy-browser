import { GiveLayoutCorner, type LayoutCorner, LayoutCornerOwner, LayoutEdge } from "@crest/contracts";

import { LiftDistance } from "../../../core/LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "../../../core/PointerDrag.svelte";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";

/**
 * Drags the joint where a side meets a bar, as the Mac's
 * `BrowserLayoutEditorCornerHandle`: along the bar gives the bar the corner,
 * down the side the side, and out toward the window's corner makes it its own.
 */
export class LayoutCornerDrag implements PointerDragSource {
    // #region Static Variables

    /** How far a drag goes before it decides. */
    private static readonly decidingDistance = 12;

    /** How far off level a drag outward runs before it means the corner itself. */
    private static readonly slant = 0.5;

    // #endregion

    // #region Variables

    public readonly otherButtonPutsBack = true;

    private readonly editor: LayoutEditorSession;
    private readonly drag: PointerDrag;
    private readonly corner: () => LayoutCorner;
    private start: PointerPlace = { x: 0, y: 0 };
    private chosen = $state.raw<LayoutCornerOwner | null>(null);

    /** Who the corner would go to if it were let go now, or null while it isn't dragged. */
    public get pending(): LayoutCornerOwner | null {
        return this.chosen;
    }

    // #endregion

    // #region Constructors

    public constructor(editor: LayoutEditorSession, corner: () => LayoutCorner) {
        this.editor = editor;
        this.corner = corner;
        this.drag = new PointerDrag(this, LiftDistance.around(LayoutCornerDrag.decidingDistance));
    }

    // #endregion

    // #region Actions - Dragging

    public press(event: PointerEvent & { currentTarget: HTMLElement }): void {
        if (!this.editor.takesChanges || this.editor.isHolding) return;
        event.stopPropagation();
        this.drag.begin(event);
    }

    /** Picks the corner, unless the click ends a drag. */
    public click(event: MouseEvent): void {
        event.stopPropagation();
        if (this.drag.activates(event)) this.editor.pickCorner(this.corner());
    }

    public canLift(): boolean {
        return true;
    }

    public lift(pressed: HTMLElement, start: PointerPlace): Element {
        this.start = start;
        return pressed;
    }

    public follow(place: PointerPlace): void {
        this.chosen = this.choice(place.x - this.start.x, place.y - this.start.y);
    }

    public async drop(): Promise<void> {
        const { chosen } = this;
        this.putBack();
        if (chosen) await this.editor.change(GiveLayoutCorner({ corner: this.corner(), owner: chosen }));
    }

    public putBack(): void {
        this.chosen = null;
    }

    private choice(x: number, y: number): LayoutCornerOwner {
        const { bar, side } = this.corner();
        const across = Math.abs(x);
        const down = Math.abs(y);
        const isOutward = (side === LayoutEdge.leading ? x < 0 : x > 0) && (bar === LayoutEdge.top ? y < 0 : y > 0);
        if (isOutward && Math.min(across, down) > LayoutCornerDrag.slant * Math.max(across, down))
            return LayoutCornerOwner.own;
        return across > down ? LayoutCornerOwner.bar : LayoutCornerOwner.side;
    }

    // #endregion
}

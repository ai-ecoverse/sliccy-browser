import { type LayoutShare, ShareLayoutRoom } from "@crest/contracts";

import { LiftDistance } from "../../../core/LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "../../../core/PointerDrag.svelte";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
import type { LayoutShareLine } from "./LayoutShareLine";

/**
 * Splits the room two growing pieces share as the line between them is
 * dragged, as the Mac's `BrowserLayoutEditorCanvas` does: both draw at each
 * share the line snaps to, and keep the one it is let go at.
 */
export class LayoutShareDrag implements PointerDragSource {
    // #region Static Variables

    private static readonly distance = 1;

    // #endregion

    // #region Variables

    public readonly otherButtonPutsBack = true;

    private readonly editor: LayoutEditorSession;
    private readonly drag: PointerDrag;
    private pressed: LayoutShareLine | null = null;
    private line = $state.raw<LayoutShareLine | null>(null);
    private snapped: LayoutShare | null = null;

    public get isHeld(): boolean {
        return this.line !== null;
    }

    // #endregion

    // #region Constructors

    public constructor(editor: LayoutEditorSession) {
        this.editor = editor;
        this.drag = new PointerDrag(this, LiftDistance.around(LayoutShareDrag.distance));
    }

    // #endregion

    // #region Actions - Dragging

    /** Takes a press on `line`. */
    public press(event: PointerEvent & { currentTarget: HTMLElement }, line: LayoutShareLine): void {
        if (!this.editor.takesChanges || this.editor.isHolding) return;
        event.stopPropagation();
        this.pressed = line;
        this.drag.begin(event);
    }

    public cancel(): void {
        this.drag.cancel();
    }

    public canLift(): boolean {
        return this.pressed !== null;
    }

    public lift(): Element | null {
        const { editor, pressed } = this;
        this.pressed = null;
        if (!pressed || !editor.element) return null;
        this.line = pressed;
        this.snapped = pressed.share;
        return editor.element;
    }

    public follow(place: PointerPlace): void {
        const { editor, line } = this;
        if (!line || !editor.shown) return;
        const share = line.shareAt(place);
        if (share === this.snapped) return;
        this.snapped = share;
        const edit = ShareLayoutRoom({ id: line.first.id, otherId: line.second.id, share });
        editor.draft.propose(editor.shown, share === line.share ? null : edit);
    }

    public async drop(): Promise<void> {
        const { editor, line } = this;
        const edit = await editor.draft.settled();
        if (edit && this.line === line) await editor.change(edit);
        this.putBack();
    }

    public putBack(): void {
        this.line = null;
        this.snapped = null;
        this.editor.draft.clear();
    }

    // #endregion
}

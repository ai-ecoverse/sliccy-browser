import { type LayoutPiece, SizeLayoutPiece, type StandingPiece } from "@crest/contracts";

import { LiftDistance } from "../../../core/LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "../../../core/PointerDrag.svelte";
import type { PieceStretch } from "./LayoutEditorFacts.svelte";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
import type { LayoutPieceSide } from "./LayoutPieceSide";
import { LayoutPieceSize } from "./LayoutPieceSize";

/**
 * Sizes the picked piece as one of its grabbers is dragged, as the Mac's
 * `BrowserLayoutEditorSizing`: in units along its run, and over the columns
 * of a wide side. The core says how small and large it goes; the rest of the
 * layout makes room as it moves.
 */
export class LayoutPieceGrabber implements PointerDragSource {
    // #region Static Variables

    private static readonly distance = 1;

    // #endregion

    // #region Variables

    public readonly otherButtonPutsBack = true;

    private readonly editor: LayoutEditorSession;
    private readonly drag: PointerDrag;
    private pressed: LayoutPieceSide | null = null;
    private side = $state.raw<LayoutPieceSide | null>(null);
    private start: PointerPlace = { x: 0, y: 0 };
    private stood: StandingPiece | null = null;
    private piece: LayoutPiece | null = null;
    private limited = $state(false);
    private stretched = $state.raw<PieceStretch | null>(null);

    /** The side of the piece dragged, or null while none is. */
    public get held(): LayoutPieceSide | null {
        return this.side;
    }

    public get isHeld(): boolean {
        return this.side !== null;
    }

    /** Whether the grabber asks for less than the piece goes down to. */
    public get isAtLimit(): boolean {
        return this.limited;
    }

    /** The piece whose edge follows the pointer between sizes, and how long it stands. */
    public get stretch(): PieceStretch | null {
        return this.stretched;
    }

    // #endregion

    // #region Constructors

    public constructor(editor: LayoutEditorSession) {
        this.editor = editor;
        this.drag = new PointerDrag(this, LiftDistance.around(LayoutPieceGrabber.distance));
    }

    // #endregion

    // #region Actions - Dragging

    /** Takes a press on the grabber at `side` of the picked piece. */
    public press(event: PointerEvent & { currentTarget: HTMLElement }, side: LayoutPieceSide): void {
        if (!this.editor.takesChanges || this.editor.isHolding) return;
        event.stopPropagation();
        this.pressed = side;
        this.drag.begin(event);
    }

    public cancel(): void {
        this.drag.cancel();
    }

    public canLift(): boolean {
        return this.pressed !== null;
    }

    public lift(_pressed: HTMLElement, start: PointerPlace): Element | null {
        const { editor, pressed } = this;
        const place = editor.selected;
        this.pressed = null;
        this.stood = place && editor.standingOf(place.piece.id);
        if (!pressed || !place || !this.stood || !editor.element) return null;
        this.piece = place.piece;
        this.start = start;
        this.side = pressed;
        return editor.element;
    }

    public follow(place: PointerPlace): void {
        const { editor, piece, side, start, stood } = this;
        if (!piece || !side || !stood || !editor.shown) return;
        const size = new LayoutPieceSize(piece, stood);
        const drawn = side.dragged(stood.frame, place.x - start.x, place.y - start.y);
        this.limited = size.isPastLeast(drawn, side.runs(stood), side.crosses(stood));
        const sized = {
            ...size.standing,
            ...(side.runs(stood) && size.along(drawn)),
            ...(side.crosses(stood) && size.across(drawn, side.leads)),
        };
        this.stretched =
            stood.resizing.followsGrabber && side.runs(stood) ? { id: piece.id, length: size.length(drawn) } : null;
        editor.draft.propose(editor.shown, SizeLayoutPiece({ id: piece.id, ...sized }));
    }

    public async drop(): Promise<void> {
        const { editor, piece } = this;
        const edit = await editor.draft.settled();
        if (edit && this.piece === piece) await editor.change(edit);
        this.putBack();
    }

    public putBack(): void {
        this.side = null;
        this.stood = null;
        this.piece = null;
        this.stretched = null;
        this.limited = false;
        this.editor.draft.clear();
    }

    // #endregion
}

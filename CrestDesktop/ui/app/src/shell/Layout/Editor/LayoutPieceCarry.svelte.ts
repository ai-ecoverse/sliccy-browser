import { untrack } from "svelte";

import {
    AimLayoutPiece,
    type LayoutAim,
    type LayoutCorner,
    type LayoutEdge,
    type LayoutFrame,
    type LayoutPiece,
    type LayoutTarget,
    type StandLayout,
} from "@crest/contracts";

import { FrameAnswer } from "../../../core/FrameAnswer.svelte";
import { LiftDistance } from "../../../core/LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "../../../core/PointerDrag.svelte";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
import { LayoutEditorText } from "./LayoutEditorText";
import { LayoutLanding } from "./LayoutLanding";
import type { LayoutLift } from "./LayoutLift";

/**
 * Carries a piece in the editor from where it is pressed to where it lands,
 * as the Mac's session does: the core aims it over the layout as it stood
 * when it was picked up, so the room the others make for it never moves its
 * aim, and says how the layout would look with it there.
 */
export class LayoutPieceCarry implements PointerDragSource {
    // #region Static Variables

    /** How far a press moves before it carries the piece it is on, as the Mac's `liftDistance`. */
    private static readonly distance = 3;

    // #endregion

    // #region Variables

    public readonly otherButtonPutsBack = true;

    private readonly editor: LayoutEditorSession;
    private readonly drag: PointerDrag;
    private readonly answer: FrameAnswer<AimLayoutPiece>;
    private pressed: LayoutLift | null = null;
    private drawn: StandLayout | null = null;
    private grab = 0;
    private aim: LayoutAim | null = null;
    private lifted = $state.raw<LayoutLift | null>(null);
    private place = $state.raw<PointerPlace | null>(null);
    private held = $state.raw<LayoutEdge | null>(null);

    /** The piece carried, or null while none is. */
    public get piece(): LayoutPiece | null {
        return this.lifted?.piece ?? null;
    }

    /** What the person carries, or null. */
    public get carried(): LayoutLift | null {
        return this.lifted;
    }

    /** Where the pointer carrying it is, in the window. */
    public get pointer(): PointerPlace | null {
        return this.place;
    }

    /** The side that was the window's sidebar as the piece was picked up, which keeps its width until it lands. */
    public get sidebar(): LayoutEdge | null {
        return this.held;
    }

    /** How far across the piece it is held. */
    public get grabbed(): number {
        return this.grab;
    }

    /** Whether something is carried, a drop that still waits included. */
    public get isLifted(): boolean {
        return this.lifted !== null;
    }

    /** Where the piece would land, or null where that is nowhere. */
    public readonly target: LayoutTarget | null = $derived.by(() =>
        this.lifted ? (this.answer.current?.target ?? null) : null,
    );

    /** The side or bar the piece would land in, and the corner. */
    public readonly along: LayoutEdge | null = $derived.by(() =>
        this.lifted ? (this.answer.current?.along ?? null) : null,
    );
    public readonly into: LayoutCorner | null = $derived.by(() =>
        this.lifted ? (this.answer.current?.into ?? null) : null,
    );

    /** Why it can't land where it is held, in words, or null. */
    public get problem(): string | null {
        return this.lifted ? (this.editor.draft.problem?.message ?? null) : null;
    }

    /** What the tray says of the carry: what letting go does, or where to go. */
    public get status(): string | null {
        const { lifted, problem, target } = this;
        if (!lifted) return null;
        if (problem) return problem;
        if (!target)
            return lifted.isPlaced && lifted.mayRemove
                ? "Drop it here to remove it"
                : "Drop it on an edge, or between pieces";
        return LayoutLanding.at(target).removes ? `Release to remove ${LayoutEditorText.name(lifted.piece)}` : null;
    }

    // #endregion

    // #region Constructors

    public constructor(editor: LayoutEditorSession) {
        this.editor = editor;
        this.drag = new PointerDrag(this, LiftDistance.around(LayoutPieceCarry.distance));
        this.answer = new FrameAnswer(editor.session, () => this.question());
        $effect(() => {
            const aim = this.answer.current;
            untrack(() => this.follows(aim));
        });
        $effect(() => () => this.answer.end());
    }

    // #endregion

    // #region Actions - Pressing

    /** Takes a press on what `lift` picks up, which carries it once the pointer moves far enough. */
    public press(event: PointerEvent & { currentTarget: HTMLElement }, lift: LayoutLift): void {
        if (!this.editor.takesChanges || this.editor.isHolding) return;
        event.stopPropagation();
        this.pressed = lift;
        this.drag.begin(event);
    }

    /** Whether `event` is a click of its own, rather than the end of a drag. */
    public activates(event: UIEvent): boolean {
        return this.drag.activates(event);
    }

    /** Picks the piece or button `id`, unless the click ends a drag. */
    public click(event: MouseEvent, id: string): void {
        if (this.activates(event)) this.editor.pick(id);
    }

    /** Puts the piece back where it was. */
    public cancel(): void {
        this.drag.cancel();
    }

    // #endregion

    // #region Actions - Carrying

    public canLift(): boolean {
        return this.pressed !== null;
    }

    public lift(_pressed: HTMLElement, start: PointerPlace): Element | null {
        const { editor, pressed } = this;
        this.pressed = null;
        if (!pressed || !editor.drawn || !editor.element) return null;
        this.drawn = editor.drawn;
        this.grab = pressed.grab(start);
        this.aim = null;
        this.place = start;
        this.held = editor.sidebar;
        this.lifted = pressed;
        editor.letGo();
        this.answer.ask();
        return editor.element;
    }

    public follow(place: PointerPlace): void {
        this.place = place;
        this.answer.ask();
    }

    /** Lands the piece where it is held, if the core keeps it there, or puts it back and says why it doesn't. */
    public async drop(): Promise<void> {
        const { editor, lifted } = this;
        const { shown } = editor;
        const aim = await this.answer.final();
        if (!lifted || this.lifted !== lifted || !shown) return;
        const edit = aim?.target ? lifted.edit(aim.target) : null;
        editor.draft.propose(shown, edit);
        const kept = await editor.draft.settled();
        if (this.lifted !== lifted) return;
        const { problem } = this;
        const landed = kept !== null && editor.draft.candidate !== null && (await editor.change(kept));
        this.putBack();
        if (landed) {
            editor.pick(lifted.cellId ?? lifted.piece.id);
            return;
        }
        if (problem) editor.say(problem);
    }

    /** Ends the carry with the layout as it stood. */
    public putBack(): void {
        this.lifted = null;
        this.place = null;
        this.held = null;
        this.drawn = null;
        this.aim = null;
        this.answer.end();
        this.editor.draft.clear();
    }

    private question(): AimLayoutPiece | null {
        const { aim, drawn, editor, grab, lifted, place } = this;
        if (!lifted || !drawn || !place) return null;
        const opened = this.opened();
        return AimLayoutPiece({
            drawn,
            carried: lifted.piece,
            grab,
            pointer: place,
            previous: aim,
            opened,
            spot: opened && (editor.standing?.landing ?? null),
        });
    }

    /** Where the group the piece went in with draws now, with a spot open for it, or null where it is in none. */
    private opened(): LayoutFrame | null {
        const target = this.aim?.target;
        const id = target && LayoutLanding.at(target).groupId;
        return id && this.editor.draft.candidate ? (this.editor.standingOf(id)?.frame ?? null) : null;
    }

    /** Has the layout make room where `next` lands the piece, which only another target changes. */
    private follows(next: LayoutAim | null): void {
        const { editor, lifted } = this;
        if (!lifted || !next || next === this.aim) return;
        this.aim = next;
        if (next.isNew && editor.shown)
            editor.draft.propose(editor.shown, next.target ? lifted.edit(next.target) : null);
    }

    // #endregion
}

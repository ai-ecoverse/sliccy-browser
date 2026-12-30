import { untrack } from "svelte";

import {
    AddLayoutAction,
    AddLayoutPiece,
    ApplyLayoutPreset,
    type BrowserCommand,
    ChangeDeviceLayout,
    type DeviceLayout,
    DeviceLayoutStatics,
    type Intent,
    LayoutCorner,
    LayoutEdge,
    type LayoutEdit,
    type LayoutHistory,
    LayoutHistoryStatics,
    type LayoutPiece,
    type LayoutPieceKind,
    type LayoutPreset,
    messageOfRejection,
    MirrorDeviceLayout,
    MoveLayoutPiece,
    OpenLayoutEdge,
    RedoLayoutChange,
    RemoveLayoutPiece,
    ReorderLayoutAction,
    ResetDeviceLayout,
    type StandingLayout,
    type StandingPiece,
    StandLayout,
    UndoLayoutChange,
} from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import { FrameAnswer } from "../../../core/FrameAnswer.svelte";
import type { Session } from "../../../Session";
import { ShownPage } from "../../ShownPage";
import type { WindowChromeLayout } from "../../WindowChromeLayout.svelte";
import type { LayoutPieces } from "../LayoutPieces.svelte";
import type { WindowLayout } from "../WindowLayout.svelte";
import { LayoutComponentSamples } from "./LayoutComponentSamples.svelte";
import { LayoutDraft } from "./LayoutDraft.svelte";
import { LayoutEdgeDrag } from "./LayoutEdgeDrag.svelte";
import { LayoutEditorFacts } from "./LayoutEditorFacts.svelte";
import { LayoutEditorRegion } from "./LayoutEditorRegion";
import type { LayoutEditorState } from "./LayoutEditorState.svelte";
import { LayoutFaceContents } from "./LayoutFaceContents.svelte";
import { LayoutPieceCarry } from "./LayoutPieceCarry.svelte";
import { LayoutPieceGrabber } from "./LayoutPieceGrabber.svelte";
import { LayoutPlace } from "./LayoutPlace";
import { LayoutRefusal } from "./LayoutRefusal";
import { LayoutSelection } from "./LayoutSelection";
import { LayoutShareDrag } from "./LayoutShareDrag.svelte";
import { LayoutShareLine } from "./LayoutShareLine";
import { LayoutEditorMenus } from "./Menus/LayoutEditorMenus";

/**
 * One window's layout editing while its editor shows, as the Mac's
 * `BrowserLayoutEditorSession`: what is picked, carried, sized or dragged,
 * and the changes made. Every change is an edit the core makes to the layout
 * it holds at the revision this window last read, so one made elsewhere is
 * never overwritten; the core owns what is legal and what Undo takes back.
 */
export class LayoutEditorSession {
    // #region Static Variables

    /** The first control among the settings of what is picked that the keyboard may come to. */
    private static readonly firstSetting =
        '.layout-tray-settings .layout-setting :is(button, input, select, [tabindex]):not([tabindex="-1"], :disabled)';

    // #endregion

    // #region Variables

    public readonly session: Session;
    public readonly facts: LayoutEditorFacts;

    /** What the editor's pieces show of this window. */
    public readonly contents: LayoutFaceContents;

    /** The window's chrome, whose sidebar keeps the width a drag leaves it. */
    public readonly chrome: WindowChromeLayout;

    /** How each component looks as a piece of it starts. */
    public readonly samples: LayoutComponentSamples;

    /** The menus the editor opens. */
    public readonly menus: LayoutEditorMenus;

    /** The layout as what the pointer holds would leave it. */
    public readonly draft: LayoutDraft;

    /** Carries a piece from where it is pressed to where it lands. */
    public readonly carry: LayoutPieceCarry;

    /** Sizes the picked piece by its grabbers. */
    public readonly grabber: LayoutPieceGrabber;

    /** Splits the room the picked piece shares with the one it grows beside. */
    public readonly sharing: LayoutShareDrag;

    /** Drags the window's edges, and opens the closed ones. */
    public readonly edges: LayoutEdgeDrag;

    /** The editor's element, which holds the pointer while a drag redraws what was pressed. */
    public element = $state<HTMLElement | null>(null);

    /** Whether the editor asks before it goes back to the default layout. */
    public confirmsReset = $state(false);

    /** What the tray's actions are narrowed to. */
    public search = $state("");

    private readonly state: LayoutEditorState;
    private readonly layout: WindowLayout;
    private readonly answer: FrameAnswer<StandLayout>;
    private asked: StandLayout | null = null;

    /** Whether the page still filled the screen as the editor opened, and has the focus until it is back in its place. */
    private waitsForPage = false;
    private picked = $state.raw<LayoutSelection | null>(null);
    private pickedButton = $state<string | null>(null);
    private refusal = $state<string | null>(null);

    /** The layout every window wears now. */
    public get shown(): DeviceLayout | null {
        return this.session.state.deviceLayout;
    }

    /** The layout the editor draws: with what the pointer holds where it would land, or at the size it would have. */
    public get rendered(): DeviceLayout | null {
        return this.draft.candidate ?? this.shown;
    }

    /** Where everything stands in the editor, or null before the core first says. */
    public get standing(): StandingLayout | null {
        return this.answer.current;
    }

    /** What the core was last asked of the layout, which a piece picked up now aims by. */
    public get drawn(): StandLayout | null {
        return this.asked;
    }

    /** The side that keeps the window's own sidebar width, or null where the layout has none. */
    public get sidebar(): LayoutEdge | null {
        return this.layout.described?.sidebar ?? null;
    }

    /** The edges that never hide, for a corner beside them holds its own pieces. */
    public get keptShown(): readonly LayoutEdge[] {
        return this.layout.described?.keptShown ?? [];
    }

    /** What the core can take back, make again and reset. */
    public get history(): LayoutHistory {
        return this.session.state.layoutHistory ?? LayoutHistoryStatics.none;
    }

    /** Whether the layout takes changes: not when a later build wrote it, nor at its last revision. */
    public get takesChanges(): boolean {
        const { shown } = this;
        return shown !== null && !shown.isReadOnly && shown.revision < DeviceLayoutStatics.maximumRevision;
    }

    /** Each side and bar the layout opens, as it stands, after the title bar where the window's buttons keep one. */
    public readonly regions: readonly LayoutEditorRegion[] = $derived.by(() => {
        const all = this.rendered?.regions ?? [];
        const { window } = this.standing ?? {};
        const band = window?.buttons?.band;
        const top = band && all.find((region) => region.edge === LayoutEdge.top && region.extent === 0);
        const open = (window?.edges ?? []).flatMap((placed) => {
            const region = all.find((candidate) => candidate.edge === placed.edge && candidate.extent > 0);
            return region ? [LayoutEditorRegion.open(region, placed)] : [];
        });
        return top ? [LayoutEditorRegion.titleBar(top, band.frame), ...open] : open;
    });

    /** What is picked, or null. */
    public get selection(): LayoutSelection | null {
        return this.picked;
    }

    /** Where the picked piece stands, or null while none is picked. */
    public readonly selected: LayoutPlace | null = $derived.by(() => {
        const id = this.picked?.pieceId;
        const { shown } = this;
        return id && shown ? LayoutPlace.of(id, shown) : null;
    });

    /** The button picked in the picked group or field, or null while the piece itself is. */
    public readonly button: string | null = $derived.by(() => {
        const { pickedButton, selected } = this;
        return pickedButton && selected?.includes(pickedButton) ? pickedButton : null;
    });

    /** The line between the picked piece and the one it grows beside, or null while there is none or something else is held. */
    public readonly shareLine: LayoutShareLine | null = $derived.by(() => {
        const { carry, edges, grabber, rendered, selected, standing } = this;
        if (!selected || !rendered || !standing || !this.takesChanges) return null;
        if (carry.isLifted || grabber.isHeld || edges.isHeld) return null;
        return LayoutShareLine.beside(selected.piece.id, standing.pieces, LayoutPlace.all(rendered));
    });

    /** What the core last refused, in words, until the next change. */
    public get message(): string | null {
        return this.refusal;
    }

    /** Whether the pointer holds something. */
    public get isHolding(): boolean {
        return this.carry.isLifted || this.grabber.isHeld || this.sharing.isHeld || this.edges.isHeld;
    }

    // #endregion

    // #region Constructors

    /** Edits the layout for the window whose pieces `pieces` are, until `state` closes. */
    public constructor(state: LayoutEditorState, pieces: LayoutPieces, chrome: WindowChromeLayout) {
        const { session } = pieces;
        this.state = state;
        this.session = session;
        this.layout = pieces.layout;
        this.chrome = chrome;
        this.contents = new LayoutFaceContents(pieces);
        this.facts = new LayoutEditorFacts(session, pieces.layout, pieces.projection, this.contents);
        this.samples = new LayoutComponentSamples(session, (pinRows) => {
            const { window } = this.facts;
            return window && this.facts.column(window, pinRows, null);
        });
        this.menus = new LayoutEditorMenus(this, pieces.menus.layer);
        this.draft = new LayoutDraft(session, this.facts);
        this.answer = new FrameAnswer(session, () => this.asked);
        this.carry = new LayoutPieceCarry(this);
        this.grabber = new LayoutPieceGrabber(this);
        this.sharing = new LayoutShareDrag(this);
        this.edges = new LayoutEdgeDrag(this);
        $effect(() => {
            const isUnseen = chrome.fullscreen.active;
            untrack(() => this.takeKeys(isUnseen));
        });
        $effect(() => {
            const question = this.question();
            untrack(() => {
                this.asked = question;
                this.answer.ask();
            });
        });
        $effect(() => () => this.answer.end());
        // What the pointer holds was aimed over a layout that no longer stands.
        $effect(() => {
            void this.shown?.revision;
            untrack(() => this.release());
        });
    }

    // #endregion

    // #region Actions - Standing

    /** Where the piece `id` stands, or null where none does. */
    public standingOf(id: string): StandingPiece | null {
        return this.standing?.pieces.find((piece) => piece.id === id) ?? null;
    }

    /** Where the piece `id` stands in the layout's own order, or null where the layout doesn't hold it. */
    public placeOf(id: string): LayoutPlace | null {
        return this.shown && LayoutPlace.of(id, this.shown);
    }

    /** Whether something stands along `edge` to pick: a side or bar the layout opens, or the title bar. */
    public stands(edge: LayoutEdge): boolean {
        return this.regions.some((region) => region.edge === edge);
    }

    private question(): StandLayout | null {
        const { carry, edges, facts, grabber, rendered } = this;
        const { window } = facts;
        if (!rendered || !window) return null;
        return StandLayout({
            layout: rendered,
            facts: window,
            column: facts.column(window, LayoutEditorSession.pinRows(rendered), grabber.stretch),
            editor: facts.editor,
            stretch: edges.stretch,
            carried: carry.piece,
            sidebar: carry.sidebar,
        });
    }

    /** How many rows of pins the piece of `layout` that holds them keeps, or none where it has no such piece. */
    private static pinRows(layout: DeviceLayout): number {
        return LayoutPlace.all(layout).find(({ piece }) => piece.kind.role.standsAsPins)?.piece.units ?? 0;
    }

    // #endregion

    // #region Actions - Picking

    /** Picks the piece `id`, or the group or field that holds the button `id`. */
    public pick(id: string): void {
        const { shown } = this;
        const place = shown && LayoutPlace.all(shown).find((candidate) => candidate.includes(id));
        if (!place) return;
        this.picked = LayoutSelection.piece(place.piece.id);
        this.pickedButton = place.piece.id === id ? null : id;
    }

    public pickRegion(edge: LayoutEdge): void {
        this.picked = LayoutSelection.region(edge);
        this.pickedButton = null;
    }

    public pickCorner(corner: LayoutCorner): void {
        this.picked = LayoutSelection.atCorner(corner);
        this.pickedButton = null;
    }

    /** Lets go of what is picked. */
    public letGo(): void {
        this.picked = null;
        this.pickedButton = null;
    }

    /** Picks the piece after the picked one in reading order, or before it. Past an end it picks none and answers false. */
    public pickNext(backwards: boolean): boolean {
        const { shown } = this;
        const places = shown ? LayoutPlace.all(shown) : [];
        const { selected } = this;
        const from = selected ? places.findIndex((place) => place.piece.id === selected.piece.id) : -1;
        const start = backwards ? places.length - 1 : 0;
        const next = places[from < 0 ? start : from + (backwards ? -1 : 1)];
        if (next) this.pick(next.piece.id);
        else this.letGo();
        return next !== undefined;
    }

    // #endregion

    // #region Actions - Keyboard

    /**
     * Takes the keyboard from a page that filled the screen as the editor opened. While it does (`isUnseen`) the editor
     * can't have it, so the page keeps the focus for the editor to take once the page is back in its place.
     */
    private takeKeys(isUnseen: boolean): void {
        if (isUnseen || this.waitsForPage) ShownPage.focus();
        if (this.waitsForPage && !isUnseen) this.element?.focus({ preventScroll: true });
        this.waitsForPage = isUnseen;
    }

    /** Gives the keyboard to the first setting of what is picked. Answers whether there was one. */
    public enterSettings(): boolean {
        const setting = this.picked && this.element?.querySelector<HTMLElement>(LayoutEditorSession.firstSetting);
        setting?.focus();
        return Boolean(setting);
    }

    /** Moves the picked piece one place along its run, or the button picked in a group one place among the group's. */
    public step(backwards: boolean, isAcross: boolean): void {
        const { button, selected } = this;
        if (!selected || !this.takesChanges || this.isHolding) return;
        const by = backwards ? -1 : 1;
        if (button && selected.piece.actions) {
            this.stepButton(selected.piece, button, by, isAcross);
            return;
        }
        const index = selected.index + by;
        if (selected.isAcross !== isAcross || index < 0 || index >= selected.count) return;
        const target = selected.target(index);
        if (target) void this.change(MoveLayoutPiece({ piece: selected.piece, target }));
    }

    private stepButton(piece: LayoutPiece, id: string, by: number, isAcross: boolean): void {
        const places = this.standingOf(piece.id)?.buttons ?? [];
        const index = places.findIndex((place) => place.cellId === id);
        const here = places[index]?.frame;
        const next = places[index + by]?.frame;
        if (!here || !next || (isAcross ? here.x === next.x : here.y === next.y)) return;
        void this.change(ReorderLayoutAction({ cellId: id, index: index + by }));
    }

    /** Takes out the button or piece picked, where the layout lets it go, and picks the one after it. */
    public async removePicked(): Promise<void> {
        const { button, selected } = this;
        if (!selected || !this.takesChanges || this.isHolding) return;
        if (selected.piece.kind.isRequired && !button) return;
        const removed = button ?? selected.piece.id;
        const cells = selected.piece.actions?.cells ?? [];
        const after = cells[(cells.findIndex((cell) => cell.id === button) + 1) % Math.max(cells.length, 1)]?.id;
        if (button) this.pick(after && after !== button ? after : selected.piece.id);
        else this.pickNext(false);
        if (!(await this.change(RemoveLayoutPiece({ id: removed })))) this.pick(removed);
    }

    /** Takes out `piece`, which its badge asks for whatever is picked. */
    public async remove(piece: LayoutPiece): Promise<void> {
        if (!this.takesChanges || this.isHolding || piece.kind.isRequired) return;
        if (this.selected?.piece.id === piece.id) await this.removeWhole();
        else await this.change(RemoveLayoutPiece({ id: piece.id }));
    }

    /** Takes out the whole piece picked, whichever of its buttons is. */
    public async removeWhole(): Promise<void> {
        this.pickedButton = null;
        await this.removePicked();
    }

    /**
     * Puts one thing away, as each press of Escape does: the question before
     * a reset, the search, what is picked, and then the editor. What the
     * pointer holds puts itself back.
     */
    public stepBack(): void {
        if (this.isHolding) return;
        if (this.confirmsReset) {
            this.confirmsReset = false;
            return;
        }
        if (this.search) {
            this.search = "";
            return;
        }
        if (this.picked) {
            this.letGo();
            return;
        }
        this.state.done();
    }

    // #endregion

    // #region Actions - Changing

    /** Has the core make `edit` as a change Undo takes back. Answers whether it did. */
    public change(edit: LayoutEdit): Promise<boolean> {
        return this.send((expectedRevision) => ChangeDeviceLayout({ edit, facts: this.facts.edit, expectedRevision }));
    }

    /** Sends the intents a setting's control holds, as the core answered them. */
    public async make(intents: readonly Intent[]): Promise<void> {
        for (const intent of intents) if (!(await this.commit(intent))) return;
    }

    /** Puts the editor away. */
    public done(): void {
        this.state.done();
    }

    /** Adds a piece of `kind` where it first fits. */
    public add(kind: LayoutPieceKind): Promise<void> {
        return this.addPart(AddLayoutPiece({ kind, id: crypto.randomUUID() }), kind.title);
    }

    /** Adds a button of `command` where it first fits. */
    public addAction(command: BrowserCommand): Promise<void> {
        return this.addPart(AddLayoutAction({ command, id: crypto.randomUUID() }), command.title);
    }

    /** Opens the closed side or bar along `edge`. */
    public open(edge: LayoutEdge): void {
        void this.change(OpenLayoutEdge({ edge, extent: LayoutEdge.standardSideWidth }));
    }

    public apply(preset: LayoutPreset): void {
        void this.send((expectedRevision) => ApplyLayoutPreset({ preset, expectedRevision }));
    }

    public undo(): void {
        void this.send((expectedRevision) => UndoLayoutChange({ expectedRevision }));
    }

    public redo(): void {
        void this.send((expectedRevision) => RedoLayoutChange({ expectedRevision }));
    }

    /** Goes back to the default layout. */
    public reset(): void {
        this.confirmsReset = false;
        void this.send((expectedRevision) => ResetDeviceLayout({ expectedRevision }));
    }

    /** Turns the layout round, what is picked crossing the window with it. */
    public async mirror(): Promise<void> {
        const { corner, edge } = this.picked ?? {};
        if (!(await this.send((expectedRevision) => MirrorDeviceLayout({ expectedRevision })))) return;
        if (edge?.isSide) this.pickRegion(LayoutEditorSession.across(edge));
        if (!corner) return;
        const side = LayoutEditorSession.across(corner.side);
        const mirrored = LayoutCorner.all.find((other) => other.side === side && other.bar === corner.bar);
        if (mirrored) this.pickCorner(mirrored);
    }

    /** Says `message` until the next change. */
    public say(message: string): void {
        this.refusal = message;
    }

    private static across(side: LayoutEdge): LayoutEdge {
        return side === LayoutEdge.leading ? LayoutEdge.trailing : LayoutEdge.leading;
    }

    private async addPart(edit: AddLayoutPiece | AddLayoutAction, title: string): Promise<void> {
        const before = this.shown?.revision;
        if (!(await this.change(edit))) return;
        if (this.shown?.revision === before) this.say(`There’s no room for ${title}.`);
        else this.pick(edit.id);
    }

    private send(intent: (expectedRevision: bigint) => Intent): Promise<boolean> {
        const { shown } = this;
        return shown ? this.commit(intent(shown.revision)) : Promise.resolve(false);
    }

    private async commit(intent: Intent): Promise<boolean> {
        this.refusal = null;
        try {
            await this.session.core.send(intent);
            return true;
        } catch (error) {
            this.refusal = LayoutEditorSession.reason(error);
            return false;
        }
    }

    /** Why the core refused a change, in words. */
    private static reason(error: unknown): string | null {
        if (!(error instanceof CoreRejection)) return null;
        const { rejection } = error;
        return LayoutRefusal.shared.respond(rejection, undefined) ?? messageOfRejection(rejection);
    }

    /** Puts back whatever the pointer holds. */
    private release(): void {
        this.carry.cancel();
        this.grabber.cancel();
        this.sharing.cancel();
        this.edges.cancel();
    }

    // #endregion
}

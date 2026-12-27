import { SvelteSet } from "svelte/reactivity";

import {
    type CarryRowId,
    KeepListedRows,
    LetRowsGo,
    PickEveryRow,
    PickRow,
    type SelectionStep,
    StepRow,
    StepSidebarSelection,
} from "@crest/contracts";

import type { Session } from "../../Session";
import { SidebarItem } from "./SidebarItem";
import type { SidebarProjection } from "./VisibleSidebar.svelte";

// #region Types

/** The state a drag carries or a selection change replaces. */
export interface SidebarSelectionState {
    readonly items: ReadonlySet<string>;
    readonly anchor: string | null;
    readonly focused: string | null;
    readonly engaged: boolean;
    readonly rangeBase: ReadonlySet<string> | null;
}

// #endregion

/**
 * A window's picks, endpoints and range, as in the Mac's BrowserTabMultiSelection.
 * The core says what each click and key picks. Steps are asked one after
 * another, each from what the one before it left, and clearing the selection
 * drops those still waiting.
 */
export class SidebarMultiSelection {
    // #region Static Variables

    private static readonly none: SidebarSelectionState = {
        items: new Set(),
        anchor: null,
        focused: null,
        engaged: false,
        rangeBase: null,
    };

    // #endregion

    // #region Variables

    private readonly core: Session["core"];
    private readonly marks: SvelteSet<string>;
    private basis: SidebarProjection | null;
    private selection: SidebarSelectionState;
    private changes: number;

    /** The picks a row's menu let go, and the revision they went with. */
    private released: { readonly picks: SidebarSelectionState; readonly revision: number } | null;

    private engaged: boolean;

    /** The steps asked so far, one after another. */
    private asked: Promise<void>;
    private waiting: number;

    /** How many steps a person took still wait, and whether the last of them leaves rows picked together. */
    private picking: number;
    private engages: boolean;

    /** Advances as the selection is replaced at once, which drops the steps still waiting. */
    private replacements: number;

    /** The ordered units of the sidebar being drawn. */
    public get units(): readonly (readonly string[])[] {
        return this.basis?.units ?? [];
    }

    /** What the selection currently holds. */
    public get current(): SidebarSelectionState {
        return this.selection;
    }

    /** Advances with each user transition, so a late action cannot replace it. */
    public get revision(): number {
        return this.changes;
    }

    /** Whether a step still waits for its answer. */
    public get isStepping(): boolean {
        return this.waiting > 0;
    }

    /** Whether a step a person took still waits, so the picks are not yet what they asked for. */
    public get isPicking(): boolean {
        return this.picking > 0;
    }

    /** Whether rows are picked together, or will be once the steps still waiting have their answers. */
    public get isEngaged(): boolean {
        return this.isPicking ? this.engages : this.selection.engaged;
    }

    // #endregion

    // #region Constructors

    /** Starts with no selection and no presented units. */
    public constructor(core: Session["core"]) {
        this.core = core;
        this.marks = new SvelteSet();
        this.basis = null;
        this.selection = $state.raw(SidebarMultiSelection.none);
        this.engaged = $state(false);
        this.changes = 0;
        this.released = null;
        this.asked = Promise.resolve();
        this.waiting = 0;
        this.picking = $state(0);
        this.engages = $state(false);
        this.replacements = 0;
    }

    // #endregion

    // #region Actions - Reading

    /** Whether an engaged selection holds this item. */
    public contains(item: string): boolean {
        return this.marks.has(item) && this.engaged;
    }

    /**
     * Whether assistive technology hears this item as selected: one of the
     * picks while a selection is engaged, and otherwise the tab the window
     * shows. A shown tab outside the engaged picks is only the current page.
     */
    public announcesSelected(item: string, isShown: boolean): boolean {
        return this.engaged ? this.marks.has(item) : isShown;
    }

    /** The position of a tab, folder or split member, or minus one while it is hidden. */
    public position(item: string | null): number {
        return item === null ? -1 : (this.basis?.positions.get(item) ?? -1);
    }

    /**
     * The engaged picks in visible order, when this item belongs to them.
     * While a step a person took waits, no item belongs to picks about to change.
     */
    public pickedWith(item: string): string[] | null {
        if (this.isPicking || !this.contains(item) || this.position(item) < 0) return null;
        return this.units.flat().filter((candidate) => this.selection.items.has(candidate));
    }

    /** Whether the selection changed after an action captured it. */
    public changedSince(expected: number | null): boolean {
        return expected !== null && expected !== this.changes;
    }

    /** Settles once no step a person took waits, one taken meanwhile included. */
    public async settled(): Promise<void> {
        while (this.isPicking) await this.asked;
    }

    // #endregion

    // #region Actions - Selecting

    /** Selects one unit quietly, toggles it, or extends a range with the supplied modifiers. */
    public click(item: string, command: boolean, shift: boolean, active: string | null): void {
        if (this.position(item) < 0) return;
        void this.take(
            PickRow({ row: SidebarItem.row(item), toggles: command, extends: shift }),
            active,
            command || shift,
        );
    }

    /** Moves by an arrow key, Home or End from `item`, or the unit in focus, and answers the unit it reached. */
    public async step(
        item: string | null,
        backwards: boolean,
        toEdge: boolean,
        shift: boolean,
        active: string | null,
    ): Promise<readonly string[] | null> {
        const row = item === null ? null : SidebarItem.row(item);
        await this.take(StepRow({ row, backwards, toEdge, extends: shift }), active, true);
        const at = this.position(this.selection.focused);
        return at < 0 ? null : this.units[at];
    }

    /** Selects all displayed units, in outline order. */
    public selectAll(units = this.units): void {
        void this.take(PickEveryRow(), null, true, units);
    }

    /** Lets go of pinned tabs a drag leaves behind, an endpoint on one moving to `next`. */
    public letGo(items: readonly string[], next: string | null): void {
        const rows = items.map(SidebarItem.row);
        void this.take(LetRowsGo({ rows, next: next === null ? null : SidebarItem.row(next) }), null, this.isEngaged);
    }

    /** Clears every pick and endpoint if the caller still owns the captured revision. */
    public clear(expected: number | null = null): void {
        if (this.changedSince(expected)) return;
        this.replace(SidebarMultiSelection.none);
        this.changes++;
    }

    /** Lets the picks go as the menu of a row outside them opens, whose Add to Selection has them back. */
    public release(): void {
        const picks = this.selection;
        this.clear();
        this.released = picks.engaged ? { picks, revision: this.changes } : null;
    }

    /** Adds the unit of the row whose menu this was chosen in, as Ctrl-click does, to the picks that menu let go. */
    public add(item: string, active: string | null): void {
        if (this.released?.revision === this.changes) this.replace(this.released.picks);
        this.click(item, true, false, active);
    }

    /** Keeps only visible picks and repairs incomplete split units without advancing the user revision. */
    public reconcile(projection: SidebarProjection | null): void {
        if (this.basis === projection) return;
        this.basis = projection;
        const { items, anchor, focused, rangeBase } = this.selection;
        if (this.isStepping || items.size > 0 || anchor || focused || rangeBase) void this.ask(KeepListedRows(), null);
    }

    // #endregion

    // #region Actions - Stepping

    /**
     * Asks for a step a person took, which no action captured before it may
     * replace. `engages` says it leaves rows picked together.
     */
    private take(step: SelectionStep, active: string | null, engages: boolean, units = this.units): Promise<void> {
        this.changes++;
        this.picking++;
        this.engages = engages;
        const replacements = this.replacements;
        return this.ask(step, active, units, () => {
            if (replacements !== this.replacements) return;
            this.picking--;
        });
    }

    private ask(step: SelectionStep, active: string | null, units = this.units, answered?: () => void): Promise<void> {
        const replacements = this.replacements;
        const rows = units.map((unit) => ({ items: unit.map(SidebarItem.row) }));
        const shown = active === null ? null : SidebarItem.row(active);
        this.waiting++;
        this.asked = this.asked.then(async () => {
            try {
                if (replacements !== this.replacements) return;
                const { items, anchor, focused, engaged, rangeBase } = this.selection;
                const next = await this.core.query(
                    StepSidebarSelection({
                        rows,
                        current: {
                            picked: [...items].map(SidebarItem.row),
                            anchor: anchor === null ? null : SidebarItem.row(anchor),
                            focus: focused === null ? null : SidebarItem.row(focused),
                            isEngaged: engaged,
                            rangeBase: rangeBase && [...rangeBase].map(SidebarItem.row),
                        },
                        step,
                        shown,
                    }),
                );
                if (replacements !== this.replacements) return;
                const key = (row: CarryRowId | null): string | null => (row ? SidebarItem.of(row) : null);
                this.keep({
                    items: new Set(next.picked.map(SidebarItem.of)),
                    anchor: key(next.anchor),
                    focused: key(next.focus),
                    engaged: next.isEngaged,
                    rangeBase: next.rangeBase && new Set(next.rangeBase.map(SidebarItem.of)),
                });
            } catch (error) {
                // The picks stay as they were, and the steps after this one still run.
                console.error("The sidebar selection did not step.", error);
            } finally {
                this.waiting--;
                answered?.();
            }
        });
        return this.asked;
    }

    private replace(next: SidebarSelectionState): void {
        this.replacements++;
        this.picking = 0;
        this.keep(next);
    }

    private keep(next: SidebarSelectionState): void {
        for (const member of this.marks) if (!next.items.has(member)) this.marks.delete(member);
        for (const member of next.items) this.marks.add(member);
        this.engaged = next.engaged;
        this.selection = next;
    }

    // #endregion
}

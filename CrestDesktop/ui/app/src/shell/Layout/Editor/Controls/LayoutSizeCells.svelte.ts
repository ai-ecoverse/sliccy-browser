import { type LayoutPiece, type LayoutSizeControl, type LayoutUnitRange, SizeLayoutPiece } from "@crest/contracts";

import { SpecialKey } from "../../../../core/SpecialKey";
import type { LayoutEditorSession } from "../LayoutEditorSession.svelte";
import { LayoutEditorText } from "../LayoutEditorText";

// #region Types

/** One size a piece may take: so many units across and down. */
interface SizeCell {
    readonly across: number;
    readonly down: number;
}

// #endregion

/** The cells a piece's size is picked from: those it takes, those the pointer would give it, and what a press makes it. */
export class LayoutSizeCells {
    // #region Static Variables

    /** How far each arrow moves from one cell to the next. */
    private static readonly steps: ReadonlyMap<SpecialKey, SizeCell> = new Map([
        [SpecialKey.leftArrow, { across: -1, down: 0 }],
        [SpecialKey.rightArrow, { across: 1, down: 0 }],
        [SpecialKey.upArrow, { across: 0, down: -1 }],
        [SpecialKey.downArrow, { across: 0, down: 1 }],
    ]);

    // #endregion

    // #region Variables

    private readonly source: () => LayoutSizeControl;
    private readonly piece: () => LayoutPiece;
    private readonly editor: () => LayoutEditorSession;
    private hovered = $state.raw<SizeCell | null>(null);

    /** Every cell, row by row. */
    public get all(): readonly SizeCell[] {
        const { across, down } = this.source();
        return Array.from({ length: across.most * down.most }, (_, index) => ({
            across: (index % across.most) + 1,
            down: Math.floor(index / across.most) + 1,
        }));
    }

    /** Whether the piece can't take the size the pointer is over. */
    public get refuses(): boolean {
        const { hovered } = this;
        if (!hovered) return false;
        const kept = this.kept(hovered);
        return kept.across !== hovered.across || kept.down !== hovered.down;
    }

    /** The size the piece stands at, in words. */
    public get readout(): string {
        const { grows, standsColumns, standsRows } = this.source();
        const columns = standsColumns === null ? null : LayoutEditorText.count(standsColumns, "column");
        const rows = standsRows === null ? null : LayoutEditorText.count(standsRows, "row");
        if (columns && rows) return grows ? `${columns}, grows` : `${standsColumns} × ${standsRows}`;
        return grows ? "Grows" : (columns ?? rows ?? "");
    }

    /** The sizes it may take, in words. */
    public get range(): string {
        const { columns, rows } = this.source();
        return [LayoutSizeCells.span(columns, "column"), LayoutSizeCells.span(rows, "row")].filter(Boolean).join(" · ");
    }

    // #endregion

    // #region Constructors

    public constructor(control: () => LayoutSizeControl, piece: () => LayoutPiece, editor: () => LayoutEditorSession) {
        this.source = control;
        this.piece = piece;
        this.editor = editor;
    }

    // #endregion

    // #region Actions - Picking

    public isTaken({ across, down }: SizeCell): boolean {
        const { takenAcross, takenDown } = this.source();
        return across <= takenAcross && down <= takenDown;
    }

    public isReached({ across, down }: SizeCell): boolean {
        const { hovered } = this;
        return hovered !== null && across <= hovered.across && down <= hovered.down;
    }

    public enter(cell: SizeCell): void {
        this.hovered = cell;
    }

    public leave(): void {
        this.hovered = null;
    }

    /** Gives the piece the size of `cell`, or the nearest it takes. */
    public pick(cell: SizeCell): void {
        const { columns, isRun, rows } = this.source();
        const { breadth, grows, id, lead } = this.piece();
        const { across, down } = this.kept(cell);
        const size = isRun
            ? { units: across, grows: false, breadth }
            : { units: rows && down, grows: rows ? false : grows, breadth: columns ? across : breadth };
        void this.editor().change(SizeLayoutPiece({ id, lead, ...size }));
    }

    /** An arrow on `cell` gives the piece the size next to it, and the keyboard goes along to that size's cell. */
    public keyDown(event: KeyboardEvent & { readonly currentTarget: HTMLElement }, cell: SizeCell): void {
        const pressed = SpecialKey.pressedBy(event);
        const step = pressed && LayoutSizeCells.steps.get(pressed);
        if (!step) return;
        event.preventDefault();
        const next = this.kept({ across: cell.across + step.across, down: cell.down + step.down });
        if (next.across === cell.across && next.down === cell.down) return;
        const index = (next.down - 1) * this.source().across.most + next.across - 1;
        event.currentTarget.parentElement?.querySelectorAll("button")[index]?.focus();
        this.pick(next);
    }

    private kept(cell: SizeCell): SizeCell {
        const { across, down } = this.source();
        return {
            across: Math.min(Math.max(cell.across, across.least), across.most),
            down: Math.min(Math.max(cell.down, down.least), down.most),
        };
    }

    private static span(range: LayoutUnitRange | null, unit: string): string | null {
        if (!range) return null;
        return range.least === range.most
            ? LayoutEditorText.count(range.least, unit)
            : `${range.least}–${LayoutEditorText.count(range.most, unit)}`;
    }

    // #endregion
}

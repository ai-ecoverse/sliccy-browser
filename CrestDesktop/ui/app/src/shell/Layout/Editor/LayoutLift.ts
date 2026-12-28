import {
    type BrowserCommand,
    type LayoutActionCell,
    type LayoutEdit,
    type LayoutFrame,
    type LayoutHeldButton,
    LayoutPiece,
    LayoutPieceKind,
    LayoutSplit,
    type LayoutTarget,
    MoveLayoutPiece,
    TakeOutLayoutAction,
} from "@crest/contracts";

import type { PointerPlace } from "../../../core/PointerDrag.svelte";
import { LayoutEditorMetrics } from "./LayoutEditorMetrics";

/** A piece as a person picks it up in the editor: one that stands in the layout, a button out of a group, or a new one. */
export class LayoutLift {
    // #region Variables

    /** The piece carried. */
    public readonly piece: LayoutPiece;

    /** The button of a group the piece was lifted out of it as, or null for one that stood on its own or is new. */
    public readonly cellId: string | null;

    /** Where it stood as it was pressed, in the window, or null for a new one. */
    private readonly stood: LayoutFrame | null;

    /** Whether it stood in the layout as it was picked up. */
    public get isPlaced(): boolean {
        return this.stood !== null;
    }

    /** How large it draws while it is carried: as it stood, no larger than a hand holds. */
    public get size(): { width: number; height: number } {
        const { carriedHeight, carriedWidth } = LayoutEditorMetrics;
        const { fieldPoints } = LayoutPieceKind;
        const free = { width: this.piece.actions ? fieldPoints : carriedWidth, height: fieldPoints };
        const { height, width } = this.stood ?? free;
        return { width: Math.min(width, carriedWidth), height: Math.min(height, carriedHeight) };
    }

    /** Whether the piece can be taken out of the layout. */
    public get mayRemove(): boolean {
        return !this.piece.kind.isRequired;
    }

    // #endregion

    // #region Constructors

    private constructor(piece: LayoutPiece, cellId: string | null, stood: LayoutFrame | null) {
        this.piece = piece;
        this.cellId = cellId;
        this.stood = stood;
    }

    // #endregion

    // #region Actions - Lifting

    /** Lifts `piece`, which stands at `stood`. */
    public static placed(piece: LayoutPiece, stood: LayoutFrame): LayoutLift {
        return new LayoutLift(piece, null, stood);
    }

    /** Lifts a new piece of `kind` out of the tray. */
    public static component(kind: LayoutPieceKind): LayoutLift {
        return new LayoutLift(LayoutLift.unsized(crypto.randomUUID(), kind, []), null, null);
    }

    /** Lifts a new button of `command` out of the tray. */
    public static action(command: BrowserCommand): LayoutLift {
        const cell = { id: crypto.randomUUID(), command, hides: false };
        return new LayoutLift(LayoutLift.unsized(crypto.randomUUID(), LayoutPieceKind.actions, [cell]), null, null);
    }

    /** Lifts the button `cell`, which stands at `stood`, out of its group. */
    public static grouped(cell: LayoutActionCell, stood: LayoutFrame): LayoutLift {
        return new LayoutLift(LayoutLift.unsized(crypto.randomUUID(), LayoutPieceKind.actions, [cell]), cell.id, stood);
    }

    /** Lifts `button`, which stands at `stood`, out of the address field that holds it. */
    public static held(button: LayoutHeldButton, stood: LayoutFrame): LayoutLift {
        const { command, hides, id } = button;
        const cell = { id: crypto.randomUUID(), command, hides };
        return new LayoutLift(LayoutLift.unsized(id, LayoutPieceKind.actions, [cell]), null, stood);
    }

    /** A piece of no size of its own yet, which the core gives the one it starts with where it lands. */
    private static unsized(id: string, kind: LayoutPieceKind, cells: readonly LayoutActionCell[]): LayoutPiece {
        return LayoutPiece({
            id,
            kind,
            units: 0,
            grows: false,
            breadth: 0,
            weight: 1,
            holds: null,
            lead: 0,
            startsLine: false,
            hidesTitle: false,
            keepsRoom: false,
            limitsPins: false,
            iconSize: null,
            actions:
                kind === LayoutPieceKind.actions
                    ? { split: LayoutSplit.columns, cells, stays: cells.length === 0 }
                    : null,
            isSized: false,
        });
    }

    // #endregion

    // #region Actions - Landing

    /** How far across the piece it was pressed at `start`, from nothing to one. */
    public grab(start: PointerPlace): number {
        const { stood } = this;
        if (!stood || stood.width <= 0) return 0.5;
        return Math.min(Math.max((start.x - stood.x) / stood.width, 0), 1);
    }

    /** The edit that lands the piece at `target`. */
    public edit(target: LayoutTarget): LayoutEdit {
        const { cellId, piece } = this;
        return cellId ? TakeOutLayoutAction({ cellId, id: piece.id, target }) : MoveLayoutPiece({ piece, target });
    }

    // #endregion
}

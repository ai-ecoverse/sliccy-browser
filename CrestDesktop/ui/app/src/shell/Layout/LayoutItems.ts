import {
    type BrowserCommand,
    type LayoutEdgePlacement,
    type LayoutItem,
    type LayoutPiece,
    LayoutPieceKind,
    type LayoutPieceRole,
    type LayoutRow,
    visitLayoutItem,
} from "@crest/contracts";

import { LayoutPiecesReader } from "./LayoutPiecesReader";
import { LayoutRowReader } from "./LayoutRowReader";

/** Reads what an edge of a layout holds: the pieces in it, and the rows its items make. */
export class LayoutItems {
    // #region Static Variables

    private static readonly piecesOf = new LayoutPiecesReader();

    private static readonly rowOf = new LayoutRowReader();

    // #endregion

    // #region Actions - Reading

    /** Every piece in `items`, in reading order. */
    public static pieces(items: readonly LayoutItem[]): readonly LayoutPiece[] {
        return items.flatMap((item) => visitLayoutItem(item, LayoutItems.piecesOf));
    }

    /** The row `item` is, or null for a piece that stands alone. */
    public static row(item: LayoutItem): LayoutRow | null {
        return visitLayoutItem(item, LayoutItems.rowOf);
    }

    /** The rows among `items`, in order. */
    public static rows(items: readonly LayoutItem[]): readonly LayoutRow[] {
        return items.flatMap((item) => LayoutItems.row(item) ?? []);
    }

    /** The piece `item` is where it is one of the Space's own, which its pages draw, or null for anything else. */
    public static ownOfSpace(item: LayoutItem): LayoutPiece | null {
        const [piece] = LayoutItems.row(item) ? [] : LayoutItems.pieces([item]);
        return piece?.kind.isPerSpace ? piece : null;
    }

    /** The row `side` starts with, which stands along the window's top, or null where it is a rail or starts with anything else. */
    public static titleRow({ form, parts }: LayoutEdgePlacement): LayoutItem | null {
        const [first] = parts.head;
        return first && !form.isRail && LayoutItems.row(first) ? first : null;
    }

    /** How far a side's first row stands in from the side's own margin, to stand `inset` in from the window's edge. */
    public static titleInset(inset: number): number {
        return Math.max(0, inset - LayoutPieceKind.sideInsetPoints);
    }

    /** Whether a piece in `items` fills `role`. */
    public static fill(items: readonly LayoutItem[], role: LayoutPieceRole): boolean {
        return LayoutItems.pieces(items).some((piece) => piece.kind.role === role);
    }

    /** Whether a button in `items` runs `command`. */
    public static run(items: readonly LayoutItem[], command: BrowserCommand): boolean {
        return LayoutItems.pieces(items).some((piece) => piece.actions?.cells.some((cell) => cell.command === command));
    }

    // #endregion
}

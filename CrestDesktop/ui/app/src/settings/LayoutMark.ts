import { LayoutPieceKind } from "@crest/contracts";

/** How a small picture of a layout marks a piece: the address field as a line, tabs as a list, and a button as a dot. */
export class LayoutMark {
    // #region Static Variables

    public static readonly field = new LayoutMark("field", 1);
    public static readonly tabs = new LayoutMark("tabs", 4);
    public static readonly pins = new LayoutMark("pins", 3);
    public static readonly spaces = new LayoutMark("spaces", 3);
    public static readonly room = new LayoutMark("room", 0);
    public static readonly button = new LayoutMark("button", 1);

    private static readonly byKind: ReadonlyMap<LayoutPieceKind, LayoutMark> = new Map([
        [LayoutPieceKind.addressField, LayoutMark.field],
        [LayoutPieceKind.openTabs, LayoutMark.tabs],
        [LayoutPieceKind.pinnedTabs, LayoutMark.pins],
        [LayoutPieceKind.spaceSwitcher, LayoutMark.spaces],
        [LayoutPieceKind.flexibleSpace, LayoutMark.room],
    ]);

    // #endregion

    // #region Variables

    /** The class its style goes by. */
    public readonly name: string;

    /** How many parts it draws. */
    public readonly count: number;

    // #endregion

    // #region Constructors

    private constructor(name: string, count: number) {
        this.name = name;
        this.count = count;
    }

    // #endregion

    // #region Actions - Finding

    /** The mark of a piece of `kind`. */
    public static of(kind: LayoutPieceKind): LayoutMark {
        return LayoutMark.byKind.get(kind) ?? LayoutMark.button;
    }

    // #endregion
}

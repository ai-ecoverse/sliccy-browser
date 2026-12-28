import {
    type DeviceLayout,
    LayoutColumnTarget,
    type LayoutCorner,
    LayoutCornerTarget,
    LayoutEdge,
    type LayoutItem,
    type LayoutPiece,
    LayoutRowTarget,
    type LayoutTarget,
} from "@crest/contracts";

import { LayoutItems } from "../LayoutItems";

/** Where a piece stands in a layout, as the Mac's `BrowserLayoutEdit.Place`: which run holds it, and its index there. */
export class LayoutPlace {
    // #region Variables

    public readonly piece: LayoutPiece;

    /** Its place in the run, counting from zero, and how many the run holds. */
    public readonly index: number;
    public readonly count: number;

    /** The side or bar it stands along, or null in a corner of its own. */
    public readonly edge: LayoutEdge | null;

    private readonly corner: LayoutCorner | null;
    private readonly rowId: string | null;

    /** Whether its run lies across, as a row does, rather than down a side. */
    public get isAcross(): boolean {
        return this.edge === null || this.rowId !== null;
    }

    /** What holds the piece, by name. */
    public get holder(): string {
        return (this.edge ?? this.corner)?.title ?? "";
    }

    // #endregion

    // #region Constructors

    private constructor(
        piece: LayoutPiece,
        run: readonly LayoutItem[],
        index: number,
        edge: LayoutEdge | null,
        corner: LayoutCorner | null,
        rowId: string | null,
    ) {
        this.piece = piece;
        this.index = index;
        this.count = run.length;
        this.edge = edge;
        this.corner = corner;
        this.rowId = rowId;
    }

    // #endregion

    // #region Actions - Reading

    /**
     * Every piece's place in the order the keyboard goes through them: the
     * top corners, the top bar, each side, the bottom bar and its corners.
     */
    public static all(layout: DeviceLayout): readonly LayoutPlace[] {
        const { top, leading, trailing, bottom } = LayoutEdge;
        return [
            ...LayoutPlace.inCorners(layout, top),
            ...[top, leading, trailing, bottom].flatMap((edge) => LayoutPlace.along(layout, edge)),
            ...LayoutPlace.inCorners(layout, bottom),
        ];
    }

    /** Where the piece `id` stands in `layout`, or null where the layout doesn't hold it. */
    public static of(id: string, layout: DeviceLayout): LayoutPlace | null {
        return LayoutPlace.all(layout).find((place) => place.piece.id === id) ?? null;
    }

    /** Whether the piece is `id`, or holds it as one of its buttons. */
    public includes(id: string): boolean {
        const { piece } = this;
        return (
            piece.id === id ||
            (piece.actions?.cells.some((cell) => cell.id === id) ?? false) ||
            (piece.holds?.some((button) => button.id === id) ?? false)
        );
    }

    /** What moves the piece to `index` of its run. */
    public target(index: number): LayoutTarget | null {
        const { corner, edge, rowId, piece } = this;
        if (corner) return LayoutCornerTarget({ corner, index });
        if (!edge) return null;
        if (rowId) return LayoutRowTarget({ edge, rowId, index });
        return LayoutColumnTarget({ edge, index, column: piece.lead });
    }

    private static along(layout: DeviceLayout, edge: LayoutEdge): readonly LayoutPlace[] {
        const items = layout.regions.find((region) => region.edge === edge)?.items ?? [];
        return items.flatMap((item, index) => {
            const row = LayoutItems.row(item);
            if (row) return LayoutPlace.run(row.items, edge, null, row.id);
            return LayoutItems.pieces([item]).map((piece) => new LayoutPlace(piece, items, index, edge, null, null));
        });
    }

    private static inCorners(layout: DeviceLayout, bar: LayoutEdge): readonly LayoutPlace[] {
        return layout.corners
            .filter((region) => region.corner.bar === bar)
            .flatMap((region) => LayoutPlace.run(region.items, null, region.corner, null));
    }

    private static run(
        items: readonly LayoutItem[],
        edge: LayoutEdge | null,
        corner: LayoutCorner | null,
        rowId: string | null,
    ): readonly LayoutPlace[] {
        return items.flatMap((item, index) =>
            LayoutItems.pieces([item]).map((piece) => new LayoutPlace(piece, items, index, edge, corner, rowId)),
        );
    }

    // #endregion
}

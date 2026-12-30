import { type LayoutEdgePlacement, type LayoutItem, type LayoutSideLine, LineSide } from "@crest/contracts";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import type { CoreConnection } from "../../Session";

// #region Types

/** The items a side stands in lines, and the side they stand down. */
interface LayoutSideLinesSource {
    readonly items: readonly LayoutItem[];
    readonly side: LayoutEdgePlacement;
}

/** An item over the columns of its side it stands on, the first counted from one, as a style sheet counts them. */
export interface LayoutLineSpot {
    readonly item: LayoutItem;
    readonly start: number;
    readonly columns: number;
}

/** What stands side by side down a side, and its share of the room the side leaves beside the lines that grow. */
export interface LayoutLine {
    readonly id: string;
    readonly spots: readonly LayoutLineSpot[];
    readonly weight: number;
    /** Whether one item takes the side's whole width. */
    readonly isWhole: boolean;
}

// #endregion

/** The items down a side in lines, as the core stands them on the side's columns, as the Mac's `BrowserLayoutLine`. */
export class LayoutSideLines {
    // #region Variables

    private readonly source: LayoutSideLinesSource;
    private readonly answer: CoreAnswer<LineSide>;

    /** The lines down the side. Until the core answers for what stands there now, each item has its own. */
    public readonly current: readonly LayoutLine[] = $derived.by(() => {
        const { items, side } = this.source;
        const byId = new Map(items.map((item) => [item.id, item]));
        const lined = this.answer.current?.lines.map((line) => LayoutSideLines.line(line, byId, side.grid.count)) ?? [];
        const placed = lined.reduce((count, line) => count + line.spots.length, 0);
        if (placed === items.length) return lined;
        return items.map((item) => ({
            id: item.id,
            spots: [{ item, start: 1, columns: side.grid.count }],
            weight: 1,
            isWhole: true,
        }));
    });

    // #endregion

    // #region Constructors

    public constructor(session: CoreConnection, source: LayoutSideLinesSource) {
        this.source = source;
        this.answer = new CoreAnswer(session, () => {
            const { items, side } = source;
            if (items.length === 0) return null;
            return LineSide({ items, columns: side.grid.count, inRail: side.form.isRail });
        });
    }

    // #endregion

    // #region Actions - Reading

    private static line(line: LayoutSideLine, items: ReadonlyMap<string, LayoutItem>, columns: number): LayoutLine {
        const spots = line.places.flatMap((place) => {
            const item = items.get(place.itemId);
            return item ? [{ item, start: place.first + 1, columns: place.columns }] : [];
        });
        const [first] = line.places;
        return {
            id: first?.itemId ?? "",
            spots,
            weight: line.weight,
            isWhole: line.places.length === 1 && (first?.columns ?? 0) >= columns,
        };
    }

    // #endregion
}

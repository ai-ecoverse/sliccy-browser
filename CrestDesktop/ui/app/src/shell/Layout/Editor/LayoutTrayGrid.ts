import type { LayoutPieceGroup } from "@crest/contracts";

// #region Types

/** One component group as it stands in the tray, and how many of its tiles stand across. */
interface PlacedGroup {
    readonly group: LayoutPieceGroup;
    readonly columns: number;
}

// #endregion

/** How many presets, components and actions stand across the tray's catalog, as the Mac's `BrowserLayoutEditorTray` fits them. */
export class LayoutTrayGrid {
    // #region Static Variables

    private static readonly gap = 10;

    private static readonly presetWidth = 120;
    private static readonly componentWidth = 200;
    private static readonly actionWidth = 96;
    private static readonly mostComponents = 4;
    private static readonly mostActions = 8;

    // #endregion

    // #region Variables

    /** How many actions stand across. */
    public readonly actions: number;

    /** How wide a component's tile stands. */
    public readonly tileWidth: number;

    private readonly width: number;
    private readonly components: number;

    // #endregion

    // #region Constructors

    /** Fits what `groups` hold across a catalog `width` wide. */
    public constructor(width: number, groups: readonly LayoutPieceGroup[]) {
        const { actionWidth, componentWidth, gap, mostActions, mostComponents } = LayoutTrayGrid;
        this.width = width;
        this.actions = this.fit(actionWidth, mostActions);
        const fit = this.fit(componentWidth, mostComponents);
        // Whole groups to a row, so no row ends in an empty column.
        const span = Math.min(fit, Math.max(1, ...groups.map((group) => group.members.length)));
        this.components = Math.max(span, fit - (fit % span));
        this.tileWidth = Math.max(0, (width - (this.components - 1) * gap) / this.components);
    }

    // #endregion

    // #region Actions - Fitting

    /** How many of `count` presets stand across: in even rows, so none stands alone under the rest. */
    public presets(count: number): number {
        const fit = this.fit(LayoutTrayGrid.presetWidth, count);
        const even = Array.from({ length: fit }, (_, index) => fit - index);
        return even.find((columns) => count % columns === 0 && 2 * columns > fit) ?? fit;
    }

    /** `groups` in rows, each row those that fit it whole. */
    public rows(groups: readonly LayoutPieceGroup[]): readonly (readonly PlacedGroup[])[] {
        const rows: PlacedGroup[][] = [];
        let used = this.components;
        for (const group of groups) {
            const columns = Math.min(group.members.length, this.components);
            if (used + columns > this.components) {
                rows.push([]);
                used = 0;
            }
            rows.at(-1)?.push({ group, columns });
            used += columns;
        }
        return rows;
    }

    private fit(least: number, most: number): number {
        const { gap } = LayoutTrayGrid;
        return Math.max(1, Math.min(most, Math.floor((this.width + gap) / (least + gap))));
    }

    // #endregion
}

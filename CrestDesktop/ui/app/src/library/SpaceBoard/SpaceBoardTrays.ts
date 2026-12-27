import type { SpaceBoardDrag } from "./SpaceBoardDrag.svelte";

/**
 * Which cards lie on a group's card, as the board lays them out now, as the
 * Mac's `BrowserSpaceBoardTrays`: every group of more than one Space, less a
 * carried Sub-Space that came out of it, and with a carried Space that stands
 * among its cards to join it. A group's card lies behind its primary's card,
 * so each Sub-Space's card stacks just above its primary's and lies on it.
 */
export class SpaceBoardTrays {
    // #region Variables

    /** The groups as they stand, each primary first. */
    private readonly groups: readonly (readonly string[])[];

    /** Where each Space stands in the order the board lays out. */
    private readonly places: ReadonlyMap<string, number>;

    // #endregion

    // #region Constructors

    /** The groups as the card `drag` carries leaves them, on a board laid out in `order`. */
    public constructor(groups: readonly (readonly string[])[], drag: SpaceBoardDrag, order: readonly string[]) {
        const { carried, joins, isOut } = drag;
        this.groups = groups.map((group) => {
            if (group[0] === joins) return [...group, ...carried];
            return isOut ? group.filter((id) => !carried.includes(id)) : group;
        });
        const places = new Map<string, number>();
        order.forEach((id, index) => {
            if (!places.has(id)) places.set(id, index);
        });
        this.places = places;
    }

    // #endregion

    // #region Actions - Reading

    /** How many cards lie on the group's card behind `spaceId`, its own included, or null when it leads no group of more. */
    public members(spaceId: string): number | null {
        const group = this.groups.find((candidate) => candidate[0] === spaceId);
        return group && group.length > 1 ? group.length : null;
    }

    /** How far a carried Sub-Space is pulled past the group of `spaceId`, or all the way where a carried Space would join it. */
    public strain(spaceId: string, drag: SpaceBoardDrag): number {
        if (drag.joins === spaceId) return 1;
        const group = this.groups.find((candidate) => candidate[0] === spaceId);
        return group?.some((id) => drag.carried.includes(id)) ? drag.strain : 0;
    }

    /**
     * Where the card of `spaceId` stacks while it lies in its place: each card
     * below the one before it, so the first lies on top as the cards are
     * dealt, and a Sub-Space just above its primary, on its group's card.
     */
    public restingLayer(spaceId: string): number {
        const own = this.places.get(spaceId) ?? 0;
        const group = this.groups.find((candidate) => candidate.includes(spaceId));
        const primary = group?.[0];
        const place = primary === undefined ? undefined : this.places.get(primary);
        if (primary === undefined || primary === spaceId || place === undefined) return -own;
        return -place + 0.5;
    }

    // #endregion
}

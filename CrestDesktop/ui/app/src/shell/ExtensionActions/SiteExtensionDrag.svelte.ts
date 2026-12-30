import {
    ArrangeSiteControlExtensions,
    type ExtensionAction,
    type LayoutFrame,
    type StripAim,
    StripKind,
} from "@crest/contracts";
import { motion } from "@crest/design";

import { SpringAnimation } from "../../animation/SpringAnimation";
import { LiftDistance } from "../../core/LiftDistance";
import { type CarriedStrip, StripDrag, type StripPress } from "../../core/StripDrag.svelte";
import type { Session } from "../../Session";

// #region Types

/** The page's extensions as Site Controls lists them. */
interface ExtensionGrid<Tile extends ExtensionAction> {
    /** Every tile, in the order the person left them. */
    readonly ordered: readonly Tile[];
}

interface ExtensionPress extends StripPress {
    readonly slot: number;
    readonly extensionIds: readonly string[];
}

// #endregion

/**
 * Moves an extension tile along Site Controls' grid, as the Mac's
 * `BrowserSiteExtensionsSection` does: the tile follows the pointer over the
 * grid, the others closing up around the place where it would land, and
 * letting it go keeps that order.
 */
export class SiteExtensionDrag<Tile extends ExtensionAction> implements CarriedStrip<ExtensionPress> {
    // #region Static Variables

    private static readonly springs = new WeakMap<Element, SpringAnimation>();

    // #endregion

    // #region Variables

    private readonly grid: ExtensionGrid<Tile>;

    public readonly session: Session;
    public readonly kind = StripKind.siteExtensions;
    public readonly landsUnheardRelease = true;
    public readonly strip: StripDrag<ExtensionPress>;

    public get contents(): string {
        return this.grid.ordered.map(({ id }) => id).join(" ");
    }

    /** The tiles as they show now: a lifted one out of its place and into the one it would land in. */
    public get shown(): readonly Tile[] {
        const { ordered } = this.grid;
        const { carried, index } = this.strip;
        return carried && index !== null ? SiteExtensionDrag.moving(ordered, carried.press.slot, index) : ordered;
    }

    /** The lifted tile, or null with none lifted. */
    public get preview(): { readonly tile: Tile; readonly frame: LayoutFrame } | null {
        const { carried } = this.strip;
        const tile = carried && this.grid.ordered[carried.press.slot];
        return tile && { tile, frame: carried.frame };
    }

    // #endregion

    // #region Constructors

    /** Carries the tiles of `grid`, whose order the core keeps on this device. */
    public constructor(session: Session, grid: ExtensionGrid<Tile>) {
        this.session = session;
        this.grid = grid;
        this.strip = new StripDrag(this, LiftDistance.around(4));
    }

    // #endregion

    // #region Actions - Dragging

    /** Takes a press on `tile`. One alone on the grid has nowhere to go. */
    public begin(event: PointerEvent & { currentTarget: HTMLElement }, tile: Tile): void {
        const { ordered } = this.grid;
        const origin = event.currentTarget.closest<HTMLElement>("[data-site-extensions]");
        const press = origin && {
            origin,
            places: [...origin.querySelectorAll<HTMLElement>("[data-site-extension]")],
            slot: ordered.findIndex(({ id }) => id === tile.id),
            isBroughtIn: false,
            // Svelte moves the tile itself as it passes others.
            holder: origin,
            extensionIds: ordered.map(({ id }) => id),
        };
        this.strip.begin(event, ordered.length > 1 ? press : null);
    }

    public async land({ extensionIds, slot }: ExtensionPress, { index }: StripAim): Promise<boolean> {
        const order = SiteExtensionDrag.moving(extensionIds, slot, index ?? slot);
        return this.session.core.sendQuietly(ArrangeSiteControlExtensions({ extensionIds: order }));
    }

    /** `items` with the one at `from` moved to `to`. */
    private static moving<Item>(items: readonly Item[], from: number, to: number): readonly Item[] {
        const moved = [...items];
        moved.splice(to, 0, ...moved.splice(from, 1));
        return moved;
    }

    // #endregion

    // #region Actions - Motion

    /** Lets the tiles a lift passes slide to their new places on the drag-source spring. */
    public static reflow(node: Element, { from, to }: { from: DOMRect; to: DOMRect }): { duration: number } {
        const spring = SiteExtensionDrag.springs.get(node) ?? new SpringAnimation(node);
        SiteExtensionDrag.springs.set(node, spring);
        const current = spring.sample();
        spring.play(
            motion.dragSource,
            [from.left - to.left + (current?.pose[0] ?? 0), from.top - to.top + (current?.pose[1] ?? 0)],
            [0, 0],
            ([x, y]) => ({ translate: `${x}px ${y}px` }),
            current?.velocity,
        );
        // Svelte moves the keyed tile; the spring owns its translation.
        return { duration: 0 };
    }

    // #endregion
}

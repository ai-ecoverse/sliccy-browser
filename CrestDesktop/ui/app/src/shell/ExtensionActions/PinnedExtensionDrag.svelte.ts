import { EngineKind, MovePinnedExtension, type SpaceState, type StripAim, StripKind } from "@crest/contracts";

import { LiftDistance } from "../../core/LiftDistance";
import { type CarriedStrip, StripDrag, type StripPress } from "../../core/StripDrag.svelte";
import type { Session } from "../../Session";

// #region Types

interface PinStripContext {
    readonly space: SpaceState;
    readonly live: boolean;
    /** The pinned extensions the strip shows, in order. */
    readonly pinned: readonly { readonly id: string }[];
}

interface PinPress extends StripPress {
    readonly spaceId: string;
    readonly extensionIds: readonly string[];
    readonly slot: number;
}

// #endregion

/** Moves a tile along its Space's pin strip, as the Mac's BrowserPinnedExtensionActionList does. */
export class PinnedExtensionDrag implements CarriedStrip<PinPress> {
    // #region Static Variables

    /** A tile moves only along its strip, so only a pointer moving along it lifts one. */
    private static readonly travel = LiftDistance.across(4);

    // #endregion

    // #region Variables

    private readonly context: PinStripContext;

    public readonly session: Session;
    public readonly kind = StripKind.pinnedExtensions;
    public readonly strip: StripDrag<PinPress>;

    public get contents(): string | null {
        const { live, space, pinned } = this.context;
        return live ? [space.id, space.profileId, ...pinned.map(({ id }) => id)].join(" ") : null;
    }

    // #endregion

    // #region Constructors

    public constructor(session: Session, context: PinStripContext) {
        this.session = session;
        this.context = context;
        this.strip = new StripDrag(this, PinnedExtensionDrag.travel);
    }

    // #endregion

    // #region Actions - Presenting

    /** The carried tile follows the pointer along the strip, and the others make room for it. */
    public position(slot: number): string | undefined {
        const { carried } = this.strip;
        return carried?.press.slot === slot ? `${carried.frame.x - carried.rest.x}px` : this.strip.shift(slot);
    }

    // #endregion

    // #region Actions - Dragging

    /** Takes a press on the tile in the place `slot`. One alone on its strip has nowhere to go. */
    public begin(event: PointerEvent & { currentTarget: HTMLElement }, slot: number): void {
        const { space, pinned } = this.context;
        const origin = event.currentTarget.parentElement;
        const press = origin && {
            origin,
            places: [...origin.querySelectorAll<HTMLElement>("[data-extension-pin]")],
            slot,
            isBroughtIn: false,
            spaceId: space.id,
            extensionIds: pinned.map(({ id }) => id),
        };
        this.strip.begin(event, pinned.length > 1 ? press : null);
    }

    public async land({ spaceId, extensionIds, slot }: PinPress, { index }: StripAim): Promise<boolean> {
        const extensionId = extensionIds[slot];
        const others = extensionIds.filter((id) => id !== extensionId);
        const beforeExtensionId = others[index ?? others.length] ?? null;
        return this.session.core
            .sendQuietly(MovePinnedExtension({ spaceId, engine: EngineKind.chromium, extensionId, beforeExtensionId }))
            .catch(() => false);
    }

    // #endregion
}

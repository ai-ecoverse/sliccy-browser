import { DesignLayout, DesignMotion } from "@crest/contracts";

import type { PointerPlace } from "./PointerDrag.svelte";

/** Whether a carry's pointer holds still, which opens what waits for it to rest. */
export class PointerRest {
    // #region Variables

    private readonly rested: () => void;
    /** Where the pointer began holding still. */
    private anchor: PointerPlace | null = null;
    private wait: ReturnType<typeof setTimeout> | null = null;
    private isResting = false;

    /** Whether the pointer has held still long enough where it is. */
    public get rests(): boolean {
        return this.isResting;
    }

    // #endregion

    // #region Constructors

    /** Calls `rested` each time the pointer comes to rest. */
    public constructor(rested: () => void) {
        this.rested = rested;
    }

    // #endregion

    // #region Actions - Following

    /** Waits anew wherever the pointer moved past the stillness it is allowed. */
    public follow(place: PointerPlace): void {
        const { anchor } = this;
        if (anchor && Math.hypot(place.x - anchor.x, place.y - anchor.y) <= DesignLayout.carryRestStillness) return;
        this.end();
        this.anchor = place;
        this.wait = setTimeout(() => {
            this.wait = null;
            this.isResting = true;
            this.rested();
        }, DesignMotion.carryRestMilliseconds);
    }

    /** Stops waiting, and leaves the pointer resting or not, as it was let go. */
    public settle(): void {
        if (this.wait !== null) clearTimeout(this.wait);
        this.wait = null;
    }

    /** Forgets the pointer. */
    public end(): void {
        this.settle();
        this.anchor = null;
        this.isResting = false;
    }

    // #endregion
}

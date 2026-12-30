import { on } from "svelte/events";

import { EnginePresentationResponder } from "@crest/contracts";

/**
 * Tells a press on a page from a page that takes the keyboard by itself, while the address is edited over it. The
 * interface hears no pointer inside a page: only that its embed took the keyboard, which a page can also do as it
 * loads, and the engine's report that the person used it. A press is both at once, and puts the edit away.
 */
export class PagePress extends EnginePresentationResponder {
    // #region Static Variables

    /** The document's one watch for presses. */
    public static readonly shared = new PagePress();

    /** How long the engine's report may come after the page took the keyboard, in milliseconds. */
    private static readonly patience = 100;

    /** How long the engine stays silent about a page after a report, in milliseconds (`kInteractionInterval`). */
    private static readonly silence = 1000;

    // #endregion

    // #region Variables

    private leave: (() => void) | null = null;
    private waiting: ReturnType<typeof setTimeout> | null = null;
    private usedAt = -Infinity;

    // #endregion

    // #region Actions - Following

    /** Calls `leave` for a press on a page, until the answered call stops it. */
    public follow(leave: () => void): () => void {
        this.leave = leave;
        // The document may only hear that it lost the keyboard, with the embed the element that has it now.
        const stop = on(window, "blur", () => {
            const { activeElement } = document;
            if (activeElement && this.waiting === null) this.mayHaveReached(activeElement, () => undefined);
        });
        return () => {
            stop();
            if (this.leave !== leave) return;
            this.leave = null;
            this.settle();
        };
    }

    /** The person used a page: pressed, touched or scrolled it. */
    public override pageInteracted(): void {
        this.usedAt = performance.now();
        if (this.waiting !== null) this.pressed();
    }

    /** Whether `target`, which took the keyboard, is a page a press may have reached; `takeBack` runs if none did. */
    public mayHaveReached(target: Element, takeBack: () => void): boolean {
        if (!this.leave || !(target instanceof HTMLEmbedElement)) return false;
        this.settle();
        const age = performance.now() - this.usedAt;
        const isUnreported = age < PagePress.silence && target.matches(":hover");
        if (age < PagePress.patience || isUnreported) {
            this.pressed();
            return true;
        }
        this.waiting = setTimeout(() => {
            this.waiting = null;
            takeBack();
        }, PagePress.patience);
        return true;
    }

    private pressed(): void {
        this.settle();
        this.leave?.();
    }

    private settle(): void {
        if (this.waiting !== null) clearTimeout(this.waiting);
        this.waiting = null;
    }

    // #endregion
}

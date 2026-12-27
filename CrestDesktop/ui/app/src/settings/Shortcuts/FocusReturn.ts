import type { Attachment } from "svelte/attachments";

/** Gives the keyboard on when the control that has it goes, which would otherwise leave it nowhere. */
export class FocusReturn {
    // #region Actions - Focus

    /** Gives the keyboard to `heir` as the control this is attached to goes. */
    public static to(heir: () => HTMLElement | undefined): Attachment<HTMLElement> {
        return (control) => () => {
            const taker = heir();
            queueMicrotask(() => FocusReturn.give(control, taker));
        };
    }

    /** Gives the keyboard `place` had to `heir`, unless something else has taken it, such as a row waiting for keys. */
    public static give(place: HTMLElement, heir: Element | null | undefined): void {
        const holder = document.activeElement;
        const isHeld = holder === document.body || place.contains(holder);
        if (isHeld && heir instanceof HTMLElement) heir.focus({ preventScroll: true });
    }

    // #endregion
}

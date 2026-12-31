import { untrack } from "svelte";
import type { Attachment } from "svelte/attachments";

import { PointerHold } from "../PointerHold";

/** The popover that opens from a piece of the layout, such as a widget's card or the list of Spaces. */
export class PieceFlyout {
    // #region Static Variables

    private static readonly panel = ".crest-popover";

    // #endregion

    // #region Variables

    /** The control it hangs from, whose press the open popover leaves to it. */
    public button: HTMLButtonElement | null = $state.raw(null);

    /** Where the control stood as it was pressed, while the popover is open. */
    public anchor: DOMRect | null = $state.raw(null);

    // #endregion

    // #region Constructors

    /**
     * While the popover is open, keeps the side or bar under it out and waits for a press on the page. One that is
     * about the shown Space closes once another is `shown`.
     */
    public constructor(shown?: () => string) {
        $effect(() => {
            if (!this.anchor || !shown) return;
            const opened = untrack(shown);
            $effect(() => {
                if (shown() !== opened) untrack(() => this.close());
            });
        });
        $effect(() => {
            if (!this.anchor) return;
            return untrack(() => this.stayOpen());
        });
    }

    // #endregion

    // #region Actions - Opening

    /** Opens the popover from `button`, or closes it. */
    public toggle(button: HTMLButtonElement): void {
        this.button = button;
        this.anchor = this.anchor ? null : button.getBoundingClientRect();
    }

    /**
     * Closes the popover. The control takes the keyboard back first, where the popover has it, so a side that hides
     * finds the keyboard in it and stays out.
     */
    public close(): void {
        if (this.anchor && document.activeElement?.closest(PieceFlyout.panel))
            this.button?.focus({ preventScroll: true });
        this.anchor = null;
    }

    /** Ties the popover to what it holds: it closes with its control, and doesn't open again with the next one. */
    public contents(): Attachment<HTMLElement> {
        return () => () => {
            this.anchor = null;
        };
    }

    /** A page takes the presses on it, so the keyboard going to it is what tells of one. */
    private stayOpen(): () => void {
        const release = PointerHold.pieceFlyout.take();
        const moved = (event: FocusEvent): void => {
            if (event.target instanceof HTMLEmbedElement) this.close();
        };
        document.addEventListener("focusin", moved);
        return () => {
            document.removeEventListener("focusin", moved);
            release();
        };
    }

    // #endregion
}

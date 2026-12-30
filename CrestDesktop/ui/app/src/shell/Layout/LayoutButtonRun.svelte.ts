import { untrack } from "svelte";
import type { Attachment } from "svelte/attachments";

import type { BrowserCommand, LayoutPiece } from "@crest/contracts";

import type { LayoutPieces } from "./LayoutPieces.svelte";

// #region Types

/** The pieces that take their shape as one, and what they draw through. */
interface LayoutButtonRunSource {
    readonly all: readonly LayoutPiece[];
    readonly pieces: LayoutPieces;
}

/** A button of a run by the identity its layout gives it. */
interface RunButton {
    readonly id: string;
    readonly command: BrowserCommand | null;
    readonly hides: boolean;
}

// #endregion

/**
 * The buttons a row leaves out while what they do can't run, as the Mac's
 * `BrowserLayoutHiddenButtons`. A button dims at once, and the row takes its
 * new shape only while nobody uses it, so no button moves or goes from under
 * the pointer or the keyboard.
 */
export class LayoutButtonRun {
    // #region Variables

    private readonly source: LayoutButtonRunSource;
    private isPointedAt = $state(false);
    private holdsFocus = $state(false);

    /** Whether the keyboard's focus is in the run now, which `holdsFocus` follows. */
    private isFocused = false;

    private out: ReadonlySet<string> = $state.raw(new Set());

    /** The buttons that would be out now. */
    private readonly wanted: ReadonlySet<string> = $derived.by(() => {
        const { all, pieces } = this.source;
        return new Set(
            all
                .flatMap((piece) => LayoutButtonRun.buttons(piece))
                .flatMap(({ id, command, hides }) => (hides && command && pieces.waits(command) ? id : [])),
        );
    });

    /** The buttons that are out of the run, as its pieces are placed by. */
    public get hidden(): readonly string[] {
        return [...this.out];
    }

    // #endregion

    // #region Constructors

    public constructor(source: LayoutButtonRunSource) {
        this.source = source;
        this.out = untrack(() => this.wanted);
        $effect(() => {
            if (!this.isPointedAt && !this.holdsFocus) this.out = this.wanted;
        });
    }

    // #endregion

    // #region Actions - Reading

    /** Every button `piece` is or holds. */
    private static buttons({ actions, holds }: LayoutPiece): readonly RunButton[] {
        return [...(actions?.cells ?? []), ...(holds ?? [])];
    }

    /** Whether the run leaves out the button `id`. */
    public leavesOut(id: string): boolean {
        return this.out.has(id);
    }

    /** Whether the run leaves out every button `piece` is. */
    public leavesOutAll({ actions }: LayoutPiece): boolean {
        const cells = actions?.cells.filter((cell) => cell.command) ?? [];
        return cells.length > 0 && cells.every((cell) => this.out.has(cell.id));
    }

    // #endregion

    // #region Actions - Using

    /** Follows the pointer and the keyboard over the run's element. */
    public attend(): Attachment<HTMLElement> {
        return (element) => {
            const listening = new AbortController();
            const options = { signal: listening.signal };
            element.addEventListener("pointerenter", () => (this.isPointedAt = true), options);
            element.addEventListener("pointerleave", () => (this.isPointedAt = false), options);
            element.addEventListener("focusin", () => this.follow(true), options);
            element.addEventListener("focusout", () => this.follow(false), options);
            return () => listening.abort();
        };
    }

    /**
     * Takes the focus's coming or going once the browser is done with it. A
     * focused button that a new layout removes loses its focus in the middle
     * of Svelte's update, where no state may change.
     */
    private follow(isFocused: boolean): void {
        this.isFocused = isFocused;
        queueMicrotask(() => (this.holdsFocus = this.isFocused));
    }

    // #endregion
}

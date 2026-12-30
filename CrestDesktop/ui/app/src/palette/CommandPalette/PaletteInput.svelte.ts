import { on } from "svelte/events";

import { ShortcutModifiers } from "@crest/contracts";

import { SpecialKey } from "../../core/SpecialKey";
import type { AddressEdit } from "../AddressEdit.svelte";
import type { CompletionInsertion } from "../CompletionEditing";
import type { PaletteField, PaletteInteraction } from "../PaletteInteraction.svelte";
import { PaletteOfferViews } from "./PaletteOfferViews";

/** Sends native field edits and commands, as BrowserPlatformCommandPaletteField does on the Mac. */
export class PaletteInput implements PaletteField {
    // #region Variables

    private readonly model: PaletteInteraction;
    private readonly embedded: boolean;
    private readonly edit?: AddressEdit;
    private readonly offers = new PaletteOfferViews(null);
    private native: HTMLInputElement | null;
    private composing: boolean;
    private focused: boolean;
    private initializedFocus: boolean;
    private selection: readonly [number, number] | null;

    /** Where the mirrored text ends, in the field's coordinates. */
    public left = $state(0);

    // #endregion

    // #region Constructors

    /** Connects the model that owns the field and its presentation. */
    public constructor(model: PaletteInteraction, embedded: boolean, edit?: AddressEdit) {
        this.model = model;
        this.embedded = embedded;
        this.edit = edit;
        this.native = null;
        this.composing = false;
        this.focused = false;
        this.initializedFocus = false;
        this.selection = null;
    }

    // #endregion

    // #region Actions - Native editing

    /** Attaches a native editor and gives it the model's text. */
    public attach(element: HTMLInputElement): () => void {
        this.native = element;
        this.model.attach(this);
        element.value = this.model.text;
        const changed = (): void => this.selectionMoved();
        document.addEventListener("selectionchange", changed);
        // select() can dispatch after a rapid dismissal. Detach with the field it belongs to.
        const stopSelect = on(element, "select", changed);
        // A tab change can blur the field while Svelte is removing its DOM.
        const stopBlur = on(element, "blur", () => this.model.rejectCompletion());
        return () => {
            stopBlur();
            stopSelect();
            document.removeEventListener("selectionchange", changed);
            this.model.attach(null);
            this.native = null;
            this.focused = false;
            this.initializedFocus = false;
        };
    }

    /** Selects the opening text and focuses when the field takes the keyboard. */
    public focus(allowed: boolean): void {
        const element = this.native;
        if (allowed && !this.focused && element) {
            element.focus();
            if (!this.initializedFocus) {
                element.select();
                if (this.edit) element.scrollLeft = 0;
                this.edit?.enter();
            }
        }
        if (element) this.initializedFocus = true;
        this.focused = allowed;
        this.report();
    }

    /** Native text entry includes paste and deleting the selected address. */
    public input(): void {
        if (!this.composing && !this.model.isReplacingText) this.edit?.reveal();
        this.report();
    }

    /** Reports the value and the browser's UTF-16 range. */
    public report(): void {
        const element = this.native;
        if (!element) return;
        const start = element.selectionStart ?? 0;
        const end = element.selectionEnd ?? 0;
        this.selection = [start, end];
        this.model.update(element.value, start, end, this.composing);
    }

    /** Reports a change of the selection while the input owns it. */
    public selectionMoved(): void {
        const element = this.native;
        if (!element || document.activeElement !== element) return;
        if (
            this.selection &&
            this.selection[0] === element.selectionStart &&
            this.selection[1] === element.selectionEnd
        )
            return;
        this.report();
    }

    /** Keeps composition local until its committed edit arrives. */
    public compose(active: boolean): void {
        if (active) this.edit?.interruptOpening();
        this.composing = active;
        if (!active && this.native?.value !== this.model.text) this.edit?.reveal();
        this.report();
    }

    /** Applies the core's accepted spelling using the range the editor chose. */
    public applyCompletion(edit: CompletionInsertion): void {
        this.native?.setRangeText(edit.text, edit.start, edit.end, "end");
        this.report();
    }

    /** Replaces the native text when entering or leaving a narrowing or filling a row URL. */
    public replaceText(text: string, selectAll = false): void {
        const element = this.native;
        if (!element) return;
        element.focus();
        element.setSelectionRange(0, element.value.length);
        if (!document.execCommand("insertText", false, text)) {
            element.setRangeText(text, 0, element.value.length, "end");
        }
        element.setSelectionRange(selectAll ? 0 : text.length, text.length);
        if (selectAll) element.scrollLeft = 0;
        this.report();
    }

    /** Selects everything in the field and shows it from its start. */
    public selectAll(): void {
        const element = this.native;
        if (!element) return;
        element.focus();
        element.select();
        element.scrollLeft = 0;
        this.report();
    }

    /** Measures the suffix's position in the field's own font. */
    public locateSuffix(mirror: HTMLSpanElement | undefined): void {
        const element = this.native;
        if (!element || !mirror) return;
        mirror.textContent = element.value;
        this.left = mirror.offsetWidth - element.scrollLeft;
    }

    // #endregion

    // #region Actions - Keys

    /** Routes the field's native commands, leaving ordinary editing to the browser. */
    public keydown(event: KeyboardEvent): void {
        if (this.composing || event.isComposing) return;
        const key = SpecialKey.pressedBy(event);
        if (key && key !== SpecialKey.escape) this.edit?.interruptOpening();
        if (key && this.press(key, event)) event.preventDefault();
        this.selectionMoved();
    }

    private press(key: SpecialKey, event: KeyboardEvent): boolean {
        if (this.edit && !this.edit.revealed) {
            if (key === SpecialKey.downArrow || key === SpecialKey.upArrow) {
                this.edit.reveal();
                return true;
            }
            if (key !== SpecialKey.returnKey && key !== SpecialKey.escape) return false;
        }
        if (key === SpecialKey.tab) {
            if (event.shiftKey || (this.model.hasCurrentFrame && !this.offers.present(this.model.tab))) return false;
            this.model.pressTab();
            return true;
        }
        if (key === SpecialKey.rightArrow) {
            if (this.model.acceptCompletion()) return true;
            if (event.shiftKey || event.ctrlKey || event.altKey || event.metaKey) return false;
            return this.model.fillSelectedAddress();
        }
        if (key === SpecialKey.end) return this.model.acceptCompletion();
        if (key === SpecialKey.downArrow) {
            if (event.altKey) this.model.step(1, true);
            else this.model.pressDown();
            return true;
        }
        if (key === SpecialKey.upArrow) {
            this.model.step(-1, event.altKey);
            return true;
        }
        if (key === SpecialKey.returnKey) {
            const mask =
                (event.ctrlKey ? ShortcutModifiers.Command : ShortcutModifiers.None) |
                (event.shiftKey ? ShortcutModifiers.Shift : ShortcutModifiers.None) |
                (event.altKey ? ShortcutModifiers.Option : ShortcutModifiers.None) |
                (event.metaKey ? ShortcutModifiers.Control : ShortcutModifiers.None);
            this.model.pressReturn(mask, this.edit?.revealed === false);
            return true;
        }
        if (key === SpecialKey.delete || key === SpecialKey.forwardDelete) {
            if (event.shiftKey && this.model.forget()) return true;
            return (
                key === SpecialKey.delete &&
                this.native?.value.length === 0 &&
                this.native.selectionStart === 0 &&
                this.model.leaveScope()
            );
        }
        if (key === SpecialKey.escape) {
            if (this.edit) {
                this.edit.escape();
                return true;
            }
            if (this.model.leaveScope()) return true;
            if (this.model.completion) {
                this.model.rejectCompletion();
                return true;
            }
            if (this.embedded) return false;
            this.model.dismiss();
            return true;
        }
        return false;
    }

    // #endregion
}

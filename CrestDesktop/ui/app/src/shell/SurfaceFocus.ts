import type { Attachment } from "svelte/attachments";

import { SpecialKey } from "../core/SpecialKey";
import { PagePress } from "./PagePress";
import { ShownPage } from "./ShownPage";
import { WindowShortcuts } from "./WindowShortcuts.svelte";

/** Focus entry and return for floating surfaces, with Tab containment for modal surfaces. */
export class SurfaceFocus {
    // #region Static Variables

    private static readonly candidates =
        "a[href], button, input, select, textarea, iframe, embed, [tabindex], [contenteditable]";
    private static readonly open: HTMLElement[] = [];
    private static readonly visible = "visible";
    /** A question that holds the keyboard until it is answered. */
    private static readonly asking = '[role="alertdialog"][aria-modal="true"]:focus-within';

    /** Whether a surface floats open, which answers Escape before what it floats over. */
    public static get isOpen(): boolean {
        return SurfaceFocus.open.some((element) => !element.inert);
    }

    // #endregion

    // #region Actions - Focus

    /** Whether this surface has the keyboard's keys: none floats above it, and no menu or question has them instead. */
    public static isFront(element: HTMLElement): boolean {
        const host = element.ownerDocument;
        if (SurfaceFocus.open.at(-1) !== element || host.querySelector('[role="menu"]:focus')) return false;
        const question = host.querySelector(SurfaceFocus.asking);
        return !question || element.contains(question) || question.contains(element);
    }

    /** Whether a surface floats over the one `selector` names, and answers Escape first. */
    public static isOver(selector: string): boolean {
        const front = SurfaceFocus.open.findLast((element) => !element.inert);
        return front !== undefined && !front.matches(selector);
    }

    /**
     * As `hold(false)`, for a surface that opens by itself: a page, which may be typed in, and a field of Crest's keep
     * the keyboard. F6 moves from the page to the surface, which hands the keyboard back to what it last came from, or
     * to the page once that is gone, as the field of a palette that was closing when the surface opened.
     */
    public static holdUnlessTyping(): Attachment<HTMLElement> {
        return SurfaceFocus.hold(false, undefined, null, true);
    }

    /** Holds focus for the mounted surface and returns it to the invoking control on dismissal. */
    public static hold(
        modal: boolean,
        initial?: string,
        invoker?: HTMLElement | null,
        opensItself = false,
        companion?: () => HTMLElement | null,
    ): Attachment<HTMLElement> {
        return (element) => {
            const host = element.ownerDocument;
            let previous = invoker ?? host.activeElement;
            const leavesFocus =
                opensItself && (previous instanceof HTMLEmbedElement || WindowShortcuts.editsText(previous));
            SurfaceFocus.open.push(element);
            // Some surfaces render their controls in a separate overlay.
            const contains = (target: Node | null): boolean =>
                element.contains(target) || !!companion?.()?.contains(target);
            const focusInitial = (): void => {
                if (!element.isConnected || contains(host.activeElement)) return;
                const target = initial ? element.querySelector<HTMLElement>(initial) : null;
                (target ?? element).focus({ preventScroll: true });
                if (target instanceof HTMLInputElement && target.hasAttribute("data-autofocus")) target.select();
            };
            const contain = (event: FocusEvent): void => {
                if (!SurfaceFocus.isFront(element) || !(event.target instanceof Element)) return;
                if (contains(event.target) || event.target.closest('[role="menu"]')) return;
                if (!PagePress.shared.mayHaveReached(event.target, focusInitial)) focusInitial();
            };
            const cycle = (event: KeyboardEvent): void => {
                if (event.defaultPrevented || !SpecialKey.tab.matches(event) || !SurfaceFocus.isFront(element)) return;
                const other = companion?.();
                const roots = other ? [element, other] : [element];
                const items = roots
                    .flatMap((root) => [...root.querySelectorAll<HTMLElement>(SurfaceFocus.candidates)])
                    .filter(
                        (item) =>
                            item.tabIndex >= 0 &&
                            !item.matches(":disabled") &&
                            !item.closest("[inert], [aria-hidden=true]") &&
                            item.getClientRects().length > 0 &&
                            getComputedStyle(item).visibility === SurfaceFocus.visible,
                    );
                const index = items.indexOf(host.activeElement as HTMLElement);
                const adjacent = index >= 0 ? items[index + (event.shiftKey ? -1 : 1)] : undefined;
                if (adjacent && !other) return;
                event.preventDefault();
                const next = adjacent ?? (event.shiftKey ? items.at(-1) : items[0]);
                (next ?? element).focus({ preventScroll: true });
            };
            const enter = (event: FocusEvent): void => {
                const from = event.relatedTarget;
                if (from instanceof Element && !element.contains(from)) previous = from;
            };
            if (opensItself) element.addEventListener("focusin", enter);
            const keyboard = companion ? host.documentElement : element;
            if (modal) {
                host.addEventListener("focusin", contain);
                keyboard.addEventListener("keydown", cycle);
            }
            queueMicrotask(() => {
                if (!leavesFocus && SurfaceFocus.isFront(element)) focusInitial();
            });
            return () => {
                const index = SurfaceFocus.open.indexOf(element);
                SurfaceFocus.open.splice(index, 1);
                host.removeEventListener("focusin", contain);
                keyboard.removeEventListener("keydown", cycle);
                element.removeEventListener("focusin", enter);
                const target = previous;
                if (!(target instanceof HTMLElement) || index !== SurfaceFocus.open.length) return;
                queueMicrotask(() => {
                    const active = host.activeElement;
                    if (active !== host.body && !contains(active)) return;
                    if (opensItself && (!target.isConnected || target === host.body)) {
                        ShownPage.focus();
                        return;
                    }
                    if (target.isConnected) target.focus({ preventScroll: true });
                });
            };
        };
    }

    // #endregion
}

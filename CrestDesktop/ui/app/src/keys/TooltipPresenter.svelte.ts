import type { Tooltip } from "./CommandTooltip.svelte";
import { TooltipPlacement } from "./TooltipPlacement";

// #region Types

/** The tooltip that shows, and where its control and the pointer stand. */
interface ShownTooltip {
    readonly tooltip: Tooltip;
    readonly placement: TooltipPlacement;
}

// #endregion

/**
 * Shows the tooltip of the control the pointer rests on, one at a time, as
 * the Mac's `CrestTooltipPresenter`: after a rest, sooner once another has
 * just left, and gone with a press, a key, a scroll or the window, not to
 * return until the pointer comes back to the control. It hears the pointer
 * for the whole window, so a disabled control has its tooltip too. Each
 * window is its own document, so the document keeps one.
 */
export class TooltipPresenter {
    // #region Static Variables

    public static readonly shared = new TooltipPresenter();

    /** How long the pointer rests before a tooltip shows, in milliseconds as each of these. */
    private static readonly rest = 1500;
    /** How long it rests while the person reads one control after another. */
    private static readonly quickRest = 500;
    /** How soon after a tooltip left the next one comes sooner. */
    private static readonly quickSpan = 500;
    /** How long a tooltip stays under a pointer that never moves away. */
    private static readonly longestStay = 10_000;
    private static readonly touchPointer = "touch";

    // #endregion

    // #region Variables

    private readonly sources = new WeakMap<Element, () => Tooltip | null>();
    private anchor: Element | null = null;
    private pointerX = 0;
    /** The rest before the tooltip shows, then its stay. */
    private timer: ReturnType<typeof setTimeout> | undefined;
    private lastLeft = Number.NEGATIVE_INFINITY;

    public shown = $state.raw<ShownTooltip | null>(null);

    private get delay(): number {
        const isQuick = performance.now() - this.lastLeft < TooltipPresenter.quickSpan;
        return isQuick ? TooltipPresenter.quickRest : TooltipPresenter.rest;
    }

    // #endregion

    // #region Constructors

    private constructor() {}

    // #endregion

    // #region Actions - Observation

    /** Shows what `read` answers while the pointer rests on `element`, until the call it answers. */
    public watch(element: Element, read: () => Tooltip | null): () => void {
        this.sources.set(element, read);
        return (): void => {
            this.sources.delete(element);
            if (this.anchor === element) this.leave();
        };
    }

    /** Hears the window's pointer and whatever the person does next, until the call it answers. */
    public listen(): () => void {
        const listeners = new AbortController();
        const heard = { capture: true, passive: true, signal: listeners.signal };
        window.addEventListener("pointerover", (event) => this.pointerOver(event), heard);
        window.addEventListener("pointermove", (event) => (this.pointerX = event.clientX), heard);
        window.addEventListener("pointerout", (event) => event.relatedTarget ?? this.leave(), heard);
        for (const act of ["pointerdown", "keydown", "wheel", "resize"]) {
            window.addEventListener(act, () => this.dismiss(), heard);
        }
        window.addEventListener("blur", () => this.dismiss(), { signal: listeners.signal });
        return (): void => {
            listeners.abort();
            this.leave();
        };
    }

    private pointerOver(event: PointerEvent): void {
        const anchor = event.pointerType === TooltipPresenter.touchPointer ? null : this.anchorOf(event.target);
        if (anchor === this.anchor) return;
        this.leave();
        if (!anchor) return;
        this.anchor = anchor;
        this.pointerX = event.clientX;
        this.timer = setTimeout(() => this.show(anchor), this.delay);
    }

    /** The nearest control around `target` that has a tooltip. */
    private anchorOf(target: EventTarget | null): Element | null {
        let element = target instanceof Element ? target : null;
        while (element && !this.sources.has(element)) element = element.parentElement;
        return element;
    }

    // #endregion

    // #region Actions - Presentation

    private show(anchor: Element): void {
        const tooltip = this.sources.get(anchor)?.();
        if (!tooltip || !anchor.isConnected) return;
        this.shown = { tooltip, placement: new TooltipPlacement(anchor.getBoundingClientRect(), this.pointerX) };
        this.timer = setTimeout(() => this.dismiss(), TooltipPresenter.longestStay);
    }

    /** The pointer left the control, which has its tooltip again when it comes back. */
    private leave(): void {
        this.dismiss();
        this.anchor = null;
    }

    private dismiss(): void {
        clearTimeout(this.timer);
        if (!this.shown) return;
        this.shown = null;
        this.lastLeft = performance.now();
    }

    // #endregion
}

import { motion, SpringMotion } from "@crest/design";

/**
 * The top bar's edit transition, as BrowserTopAddressEditor on the Mac. The
 * native field keeps focus. An inert text run lets the selection fade with
 * the address and finish its return after the editor itself has gone.
 */
export class AddressEditMotion {
    // #region Static Variables

    private static readonly centered = SpringMotion.easing(motion.addressEdit);
    private static readonly surface = SpringMotion.easing(motion.sidebarMorph);

    // #endregion

    // #region Variables

    private readonly text: typeof AddressEditMotion.centered;
    private readonly field: HTMLElement;
    private readonly tracks = new Set<Animation>();
    private readonly resting: Keyframe;
    private readonly source = new MutationObserver(() => this.cancel());
    private run?: HTMLElement;
    private resize?: ResizeObserver;
    private opening = "";

    // #endregion

    // #region Constructors

    public constructor(field: HTMLElement, alignsLeft: boolean) {
        const timing = AddressEditMotion.centered;
        this.text = alignsLeft ? { ...timing, duration: timing.duration / motion.leftAddressEditSpeed } : timing;
        this.field = field;
        this.resting = this.surfaceStyle();
    }

    // #endregion

    // #region Actions - Editing

    /** Starts with the full address selected. Native typing can interrupt the slide. */
    public enter(ready: () => void): void {
        this.play(true, ready);
    }

    /** Captures the draft while the input is still mounted, before dismissal. */
    public async leave(): Promise<void> {
        this.play(false);
        this.opening = "";
        await Promise.allSettled([...this.tracks].map((track) => track.finished));
    }

    /** A new presentation or a different page invalidates the old animation callbacks. */
    public cancel(): void {
        for (const track of this.tracks) track.cancel();
        this.tracks.clear();
        this.clearText();
    }

    private clearText(): void {
        this.source.disconnect();
        this.resize?.disconnect();
        this.run?.remove();
        this.run = undefined;
        this.resize = undefined;
    }

    // #endregion

    // #region Actions - Motion

    private play(entering: boolean, ready?: () => void): void {
        const summary = this.field.querySelector<HTMLElement>(".address-summary");
        const slot = summary?.parentElement;
        const domain = summary?.querySelector<HTMLElement>(".address-domain");
        const editor = this.field.querySelector<HTMLElement>(".address-editor");
        const input = editor?.querySelector("input");
        if (!slot || !summary || !domain || !editor || !input || !slot.clientWidth) {
            this.cancel();
            ready?.();
            return;
        }
        const start = this.run ? 1 - Number(getComputedStyle(summary).opacity) : entering ? 0 : 1;
        const surface = this.surfaceStyle();
        const buttons = [...this.field.querySelectorAll(".address-text ~ .address-swap-slot")];
        const opacity = entering || !buttons.length ? 1 : Number(getComputedStyle(buttons[0]).opacity);
        this.cancel();
        if (entering) this.opening = input.value;
        const end = entering ? 1 : 0;
        const run = this.copy(input, slot);
        this.run = run;
        const box = run.getBoundingClientRect();
        const label = domain.getBoundingClientRect();
        const route = this.field.classList.contains("one-line") ? null : summary.querySelector(".address-route");
        const host = route ? undefined : this.hostRange(input.value, domain.textContent.trim(), run);
        const matches = !!host?.matches && input.value === this.opening && domain.scrollWidth <= domain.clientWidth;
        const dx = route
            ? Math.min(label.left, route.getBoundingClientRect().left) - box.left
            : label.left - (host?.bounds.left ?? box.left);
        const dy = route ? 0 : label.top + (label.height - box.height) / 2 - box.top;
        const prefix = matches ? host.bounds.left - box.left : 0;
        const suffix = matches ? box.right - host.bounds.right : 0;
        const progress = [start, end];
        const timing = this.text;
        const travel = this.track(
            run,
            progress.map((p) => ({
                translate: `${dx * (1 - p)}px ${dy * (1 - p)}px`,
                opacity: matches ? 1 : p,
                clipPath: `inset(0 ${suffix * (1 - p)}px 0 ${prefix * (1 - p)}px)`,
            })),
            timing,
        );
        this.track(
            summary,
            progress.map((p) => ({
                translate: `${-dx * p}px ${-dy * p}px`,
                opacity: 1 - p,
            })),
            timing,
        );
        if (matches) this.track(domain, [{ opacity: 0 }, { opacity: 0 }], timing);
        if (entering) this.track(editor, [{ opacity: 0 }, { opacity: 0 }], timing);
        this.selection(input, run, progress, matches);
        const fade = AddressEditMotion.surface;
        this.track(this.field, entering ? [this.resting, surface] : [surface, this.resting], fade);
        for (const button of buttons) this.track(button, [{ opacity }, { opacity: 1 - end }], fade);

        const complete = (): void => {
            if (this.run !== run) return;
            this.clearText();
            ready?.();
        };
        void travel.finished.then(complete, complete);
        const width = slot.clientWidth;
        this.resize = new ResizeObserver(() => {
            if (this.run !== run || slot.clientWidth === width) return;
            this.cancel();
            ready?.();
        });
        this.resize.observe(slot);
        // During the return the session is already gone, so it cannot
        // withdraw the outgoing draft when the bar changes Spaces.
        if (!entering) this.source.observe(this.field, { attributeFilter: ["data-address-space"] });
    }

    private surfaceStyle(): Keyframe {
        const { backgroundColor, boxShadow } = getComputedStyle(this.field);
        return { backgroundColor, boxShadow };
    }

    private track(element: Element, frames: Keyframe[], timing: KeyframeAnimationOptions): Animation {
        const animation = element.animate(frames, timing);
        this.tracks.add(animation);
        const forget = (): void => {
            this.tracks.delete(animation);
        };
        void animation.finished.then(forget, forget);
        return animation;
    }

    // #endregion

    // #region Actions - Text

    private copy(input: HTMLInputElement, slot: HTMLElement): HTMLElement {
        const run = document.createElement("span");
        const text = getComputedStyle(input);
        const field = input.getBoundingClientRect();
        const area = slot.getBoundingClientRect();
        const inset = input.matches(":dir(rtl)")
            ? area.right - field.right + input.scrollLeft
            : field.left - area.left - input.scrollLeft;
        run.ariaHidden = "true";
        run.inert = true;
        run.textContent = input.value;
        Object.assign(run.style, {
            position: "absolute",
            insetInlineStart: `${inset}px`,
            top: `${field.top - area.top}px`,
            fontFamily: text.fontFamily,
            fontSize: text.fontSize,
            fontWeight: text.fontWeight,
            lineHeight: `${field.height}px`,
            letterSpacing: text.letterSpacing,
            color: text.color,
            direction: text.direction,
            whiteSpace: "pre",
        });
        slot.append(run);
        return run;
    }

    /** Measure the visible spelling only inside the authority, never in a path or a user name. */
    private hostRange(
        value: string,
        label: string,
        run: HTMLElement,
    ): { bounds: DOMRect; matches: boolean } | undefined {
        const authority = /^(?:[a-z][a-z\d+.-]*:)?\/\/(?:[^/?#]*@)?([^/?#]+)/i.exec(value);
        const host = authority?.[1];
        const text = run.firstChild;
        if (!text || !host || !authority) return;
        const end = authority[0].length;
        const matches = host === label || (/^www\./i.test(host) && host.slice(4) === label);
        const range = document.createRange();
        range.setStart(text, end - (matches ? label.length : host.length));
        range.setEnd(text, end);
        return { bounds: range.getBoundingClientRect(), matches };
    }

    private selection(input: HTMLInputElement, run: HTMLElement, progress: number[], matches: boolean): void {
        const start = input.selectionStart ?? 0;
        const end = input.selectionEnd ?? 0;
        if (start === end) return;
        const selected = document.createElement("span");
        selected.textContent = input.value.slice(start, end);
        run.replaceChildren(input.value.slice(0, start), selected, input.value.slice(end));
        // A crossfade already fades the whole run, including its selection.
        const frames = progress.map((p) => ({
            backgroundColor: `color-mix(in srgb, Highlight ${matches ? p * 100 : 100}%, transparent)`,
            color: `color-mix(in srgb, HighlightText ${matches ? p * 100 : 100}%, ${run.style.color})`,
        }));
        this.track(selected, frames, this.text);
    }

    // #endregion
}

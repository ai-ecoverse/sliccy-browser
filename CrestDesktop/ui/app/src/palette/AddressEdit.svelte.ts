import { untrack } from "svelte";
import type { Attachment } from "svelte/attachments";
import { on } from "svelte/events";
import type { TransitionConfig } from "svelte/transition";

import { DesignLayout, type PaletteRankedRow } from "@crest/contracts";
import { motion } from "@crest/design";

import { Timed } from "../animation/Timed";
import { SpecialKey } from "../core/SpecialKey";
import { SurfaceFocus } from "../shell/SurfaceFocus";
import type { AddressEditMotion } from "./AddressEditMotion";
import { PaletteListView } from "./CommandPalette/PaletteListView";
import { PaletteResultArea } from "./CommandPalette/PaletteResultArea";
import type { PaletteInteraction } from "./PaletteInteraction.svelte";
import type { PaletteMorph } from "./PaletteMorph.svelte";

// #region Types

enum EditPhase {
    opening,
    editing,
    closing,
}

enum ResultPhase {
    hidden,
    requested,
    collapsing,
}

// #endregion

/** One Open Location at a top field. The field and its suggestions share one keyboard and list, as on the Mac. */
export class AddressEdit {
    // #region Variables

    public readonly model: PaletteInteraction;
    public readonly field: HTMLElement;
    public readonly list: PaletteListView;
    private readonly motion: AddressEditMotion | null;

    private phase = $state(EditPhase.editing);
    private results = $state(ResultPhase.hidden);
    private area: HTMLElement | null = null;
    public cornerRadius = $state(0);
    public returning: Promise<void> | null = null;

    private get animation(): AddressEditMotion | null {
        return Timed.reducesMotion() ? null : this.motion;
    }

    public get closing(): boolean {
        return this.phase === EditPhase.closing;
    }

    public get revealed(): boolean {
        return this.results === ResultPhase.requested;
    }

    public get hidingResults(): boolean {
        return this.results === ResultPhase.collapsing;
    }

    public get showsResults(): boolean {
        return this.revealed && (this.model.rows.length > 0 || this.model.chips.length > 0);
    }

    public get selectedResult(): PaletteRankedRow | undefined {
        if (!this.showsResults || this.closing) return undefined;
        return this.model.rows.find((item) => item.id === this.model.selectedId);
    }

    // #endregion

    // #region Constructors

    public constructor(model: PaletteInteraction, field: HTMLElement, animation: AddressEditMotion | null) {
        this.model = model;
        this.field = field;
        this.list = new PaletteListView(model, "address-results");
        this.motion = animation;
        if (this.animation) this.phase = EditPhase.opening;
    }

    // #endregion

    // #region Actions - Editing

    /** The native field has taken focus and selected the full URL. */
    public enter(): void {
        if (this.phase !== EditPhase.opening) return;
        this.motion?.enter(() => {
            if (this.phase === EditPhase.opening) this.phase = EditPhase.editing;
        });
    }

    /** The native input already owns the selection. Remove the animated
     * copy without consuming the pointer or keyboard event. */
    public interruptOpening(): void {
        if (this.phase !== EditPhase.opening) return;
        this.phase = EditPhase.editing;
        this.motion?.cancel();
    }

    /** Reveal suggestions on a real edit or list request, never just by seeding the selection. */
    public reveal(): void {
        this.interruptOpening();
        if (this.closing) return;
        this.cornerRadius = 0;
        this.results = ResultPhase.requested;
    }

    /** The page can move on by itself while its address is open. A draft or an open list stays as it is. */
    public follows(address: string): Attachment<HTMLElement> {
        return () =>
            untrack(() => {
                if (!this.closing) this.model.followAddress(address, !this.revealed);
            });
    }

    /** Dismissals play in reverse. Navigation and source changes discard the session directly. */
    public dismiss(): void {
        if (this.closing) return;
        if (this.animation) {
            this.returning = this.animation.leave();
            if (this.showsResults) {
                this.phase = EditPhase.closing;
                return;
            }
        }
        this.model.dismiss();
    }

    public resultsHidden(morph: PaletteMorph): void {
        if (morph.edit !== this) return;
        if (this.hidingResults) this.results = ResultPhase.hidden;
        if (this.closing) this.model.dismiss();
    }

    /** The field and the separate suggestion layer share one keyboard focus boundary. */
    public focus(): Attachment<HTMLElement> {
        return (element) => {
            const slot = element.parentElement;
            if (!slot) return;
            // Keep the resting label in place while the editor spans the
            // hidden controls, including when the window changes width.
            const measure = (): void => {
                const field = this.field.getBoundingClientRect();
                const text = slot.getBoundingClientRect();
                const space = this.field.matches(":dir(rtl)") ? text.left - field.left : field.right - text.right;
                slot.style.setProperty("--editor-space", Math.max(0, space) + "px");
            };
            measure();
            const observer = new ResizeObserver(measure);
            observer.observe(slot);
            observer.observe(this.field);
            const release = SurfaceFocus.hold(true, ".palette-input input", null, false, () =>
                this.showsResults ? this.area : null,
            )(element);
            const stopPointer = on(element, "pointerdown", () => this.interruptOpening());
            const stop = on(element, "keydown", (event) => this.keyDown(event));
            return () => {
                stopPointer();
                stop();
                observer.disconnect();
                slot.style.removeProperty("--editor-space");
                release?.();
            };
        };
    }

    private keyDown(event: KeyboardEvent): void {
        if (event.defaultPrevented || event.isComposing || !SpecialKey.escape.matches(event)) return;
        event.preventDefault();
        this.field.querySelector<HTMLInputElement>(".palette-input input")?.focus({ preventScroll: true });
        this.escape();
    }

    public escape(): void {
        if (this.closing) return;
        const visible = this.showsResults;
        if (!this.model.restoreOpeningAddress() && !visible) {
            this.dismiss();
            return;
        }
        this.results = visible && this.animation ? ResultPhase.collapsing : ResultPhase.hidden;
    }

    // #endregion

    // #region Actions - Results

    /** Only the field with this session stays interactive through the transparent dismiss layer. */
    public excludeField(area: HTMLElement, box: DOMRect): void {
        const left = box.left + "px";
        const right = box.right + "px";
        const top = box.top + "px";
        const bottom = box.bottom + "px";
        area.style.setProperty(
            "--field-cutout",
            `polygon(evenodd, 0 0, 100% 0, 100% 100%, 0 100%, 0 0, ${left} ${top}, ${right} ${top}, ${right} ${bottom}, ${left} ${bottom}, ${left} ${top})`,
        );
    }

    public placement(morph: PaletteMorph): Attachment<HTMLDivElement> {
        return (element) => {
            this.area = element;
            const release = morph.measure(element, this.model.origin.surface, this);
            const stop = on(element, "keydown", (event) => this.keyDown(event));
            return () => {
                stop();
                release();
                if (this.area === element) this.area = null;
            };
        };
    }

    public size(height: number): PaletteResultArea {
        const chips = this.model.chips.length ? DesignLayout.paletteChipStrip.points : 0;
        return PaletteResultArea.growing(Math.max(0, height - chips));
    }

    /** Keep the list at its measured height. Only the glass and the clip
     * shrink, with the field completing the curve as the last pixels close. */
    public static collapse(node: HTMLElement, edit: AddressEdit): TransitionConfig {
        if (!edit.animation) return { duration: 0 };
        const { duration, easing } = Timed.of(motion.dismissal);
        const height = node.getBoundingClientRect().height;
        const radius = parseFloat(getComputedStyle(edit.field).borderTopLeftRadius);
        return {
            duration: duration / motion.addressResultsDismissalSpeed,
            easing,
            tick: (t) => {
                node.style.setProperty("--results-opacity", String(t));
                node.style.setProperty("--results-inset", (1 - t) * height + "px");
                edit.cornerRadius = Math.max(0, radius - height * t);
            },
        };
    }

    /** Uncover the results downwards from the field without scaling their text. */
    public static grow(node: HTMLElement, edit: AddressEdit): TransitionConfig {
        if (!edit.animation) return { duration: 0 };
        const { duration, easing } = Timed.of(motion.sidebarMorph);
        return {
            duration,
            easing,
            tick: (t) => node.style.setProperty("--results-inset", (1 - t) * 100 + "%"),
        };
    }

    // #endregion
}

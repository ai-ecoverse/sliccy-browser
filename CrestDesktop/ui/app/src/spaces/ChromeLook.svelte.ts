import { untrack } from "svelte";

import type { SpaceState } from "@crest/contracts";

import { BrandColorStyle } from "../appearance/BrandColorStyle";
import { ChromeLookColor } from "./ChromeLookColor";
import type { PagerFrame, SpacePager } from "./SpacePager";
import type { SpacePaints } from "./SpacePaints.svelte";

// #region Types

/** The window and the ordered Spaces it draws. */
export interface ChromeLookWindow {
    readonly element: HTMLElement | null | undefined;
    readonly spaces: readonly SpaceState[];
    /** Whether the device's own accent stands in for every Space's, so the chrome's accent stays as a slide moves. */
    readonly keepsAccent: boolean;
}

type Palette = ReadonlyMap<ChromeLookColor, readonly number[]>;

/** Where a frame stands between two of the pager's pages, and how far it has gone from one to the other. */
type PagerSample = ReturnType<SpacePager["interpolate"]>;

// #endregion

/**
 * Blends the look of stationary chrome across a slide, as the Mac's
 * SpaceBackdropBlend does, and its accent, as the Mac's SpaceForegroundBlend
 * mixes the chrome's accent with the pager's position.
 */
export class ChromeLook {
    // #region Static Variables

    private static readonly chrome =
        ".title-bar, .bottom-bar, .sidebar-slot .layout-row, .sidebar-slot .address-area, .sidebar-slot .space-picker-overflow";

    /** The accent the window's chrome draws in, which the window sets for the Space its chrome wears. */
    private static readonly accentProperty = "--chrome-accent";

    // #endregion

    // #region Variables

    private readonly pager: SpacePager;
    private looks = new Map<string, boolean>();
    /** Each Space's accent as CSS, or none where the device's accent stands in for them all. */
    private accents = new Map<string, string>();
    private element: HTMLElement | null = null;
    private palettes: { readonly dark: Palette; readonly light: Palette } | null = null;
    private applied: string | null = null;
    private appliedAccent: string | null = null;
    private stop: (() => void) | null = null;

    // #endregion

    // #region Constructors

    /** Follows the window's root and paint while the window is mounted. */
    public constructor(pager: SpacePager, window: ChromeLookWindow, paints: SpacePaints) {
        this.pager = pager;
        $effect(() => {
            const element = window.element;
            this.looks = new Map(window.spaces.map((space) => [space.id, paints.toneOf(space).readsLight]));
            this.accents = window.keepsAccent
                ? new Map()
                : new Map(window.spaces.map((space) => [space.id, BrandColorStyle.css(space.settings.paint.primary)]));
            untrack(() => this.follow(element));
        });
        $effect(() => () => this.detach());
    }

    // #endregion

    // #region Actions - Following

    private follow(element: HTMLElement | null | undefined): void {
        if (this.element && this.element !== element) this.detach();
        if (!element) return;
        if (!this.element) {
            this.element = element;
            this.palettes = { dark: this.readPalette(element, false), light: this.readPalette(element, true) };
            this.stop = this.pager.subscribeFrames((frame) => this.draw(frame));
        }
        this.draw(this.pager.frame, true);
    }

    private detach(): void {
        this.stop?.();
        this.stop = null;
        this.element = null;
        this.palettes = null;
        this.applied = null;
        this.appliedAccent = null;
    }

    private draw(frame: PagerFrame, force = false): void {
        const element = this.element;
        const palettes = this.palettes;
        if (!element || !palettes) return;
        const sample = frame.phase.isAtRest ? null : this.pager.interpolate(frame.position, frame.order.length);
        const fraction = this.lightness(frame, sample);
        if (fraction === null) return;
        this.drawAccent(element, this.accent(frame, sample), force);
        // Keep the chrome's CSS transitions from restarting and trailing every frame.
        const key = `${fraction.toFixed(3)}${frame.phase.isAtRest ? "" : " moving"}`;
        if (key === this.applied && !force) return;
        this.applied = key;
        const values = this.blend(palettes.dark, palettes.light, fraction);
        for (const target of element.querySelectorAll<HTMLElement>(ChromeLook.chrome)) {
            for (const [name, value] of values) target.style.setProperty(name, value);
            target.classList.toggle("look-following", !frame.phase.isAtRest);
        }
    }

    /** Gives the chrome the accent part way through a slide, or, with none, leaves it the window's. */
    private drawAccent(element: HTMLElement, accent: string | null, force: boolean): void {
        if (accent === this.appliedAccent && !force) return;
        this.appliedAccent = accent;
        for (const target of element.querySelectorAll<HTMLElement>(ChromeLook.chrome)) {
            if (accent) target.style.setProperty(ChromeLook.accentProperty, accent);
            else target.style.removeProperty(ChromeLook.accentProperty);
        }
    }

    // #endregion

    // #region Actions - Colors

    private readPalette(root: HTMLElement, light: boolean): Palette {
        const probe = document.createElement("div");
        probe.className = `space-page ${light ? "reads-light" : "reads-dark"}`;
        probe.style.display = "none";
        root.append(probe);
        const style = getComputedStyle(probe);
        const palette = new Map<ChromeLookColor, readonly number[]>();
        for (const color of ChromeLookColor.all) {
            const numbers = (style.getPropertyValue(color.name).match(/-?\d*\.?\d+/g) ?? []).map(Number);
            if (numbers.length >= 3) palette.set(color, numbers.length === 3 ? [...numbers, 1] : numbers.slice(0, 4));
        }
        probe.remove();
        return palette;
    }

    private lightness(frame: PagerFrame, sample: PagerSample): number | null {
        const at = (id: string | null | undefined): number | null =>
            id && this.looks.has(id) ? (this.looks.get(id) ? 1 : 0) : null;
        if (!sample) return at(frame.originId);
        const lower = at(frame.order[sample.lower]);
        const upper = at(frame.order[sample.upper]);
        if (lower === null || upper === null) return at(frame.originId);
        return lower + (upper - lower) * sample.fraction;
    }

    /**
     * The accents of the two Spaces a moving frame stands between, mixed as far
     * as it has gone; null at rest, or where the accent stays, as the window's
     * own accent then stands for the Space the chrome wears.
     */
    private accent(frame: PagerFrame, sample: PagerSample): string | null {
        if (!sample) return null;
        const lower = this.accents.get(frame.order[sample.lower]);
        const upper = this.accents.get(frame.order[sample.upper]);
        if (!lower || !upper) return null;
        if (lower === upper) return lower;
        return `color-mix(in srgb, ${lower}, ${upper} ${(sample.fraction * 100).toFixed(1)}%)`;
    }

    private blend(dark: Palette, light: Palette, fraction: number): [string, string][] {
        const values: [string, string][] = [];
        for (const color of ChromeLookColor.all) {
            const from = dark.get(color);
            const to = light.get(color);
            if (!from || !to) continue;
            values.push([color.name, color.mix(from, to, fraction)]);
        }
        return values;
    }

    // #endregion
}

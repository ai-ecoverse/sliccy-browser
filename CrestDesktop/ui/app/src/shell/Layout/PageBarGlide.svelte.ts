import { tick, untrack } from "svelte";

import { motion as tokens, type SpringCurve, SpringMotion } from "@crest/design";

import { Timed } from "../../animation/Timed";
import { CardSnapHold } from "../CardSnapHold";

// #region Types

/** The window whose pages move, and how far they stand below its top. */
export interface PageBarGlideSource {
    readonly root: HTMLElement | null;
    readonly top: number;
}

interface PageGlide {
    readonly animation: Animation;
    readonly curve: SpringCurve;
}

// #endregion

/** Slides the pages to their new place as a bar along the window's top comes, goes or changes height. */
export class PageBarGlide {
    // #region Variables

    private readonly source: PageBarGlideSource;
    private readonly glides = new Map<HTMLElement, PageGlide>();

    // #endregion

    // #region Constructors

    public constructor(source: PageBarGlideSource) {
        this.source = source;
        $effect.pre(() => {
            const { root, top } = this.source;
            if (root) untrack(() => this.slide(root, top));
        });
        $effect(() => () => {
            for (const { animation } of this.glides.values()) animation.cancel();
            this.glides.clear();
        });
    }

    // #endregion

    // #region Actions - Motion

    private slide(root: HTMLElement, height: number): void {
        // BrowserRootDetailSurface lays the page out once, then makes up the difference with a layer offset.
        const pages = [...root.querySelectorAll<HTMLElement>(".space-content-page > .page-columns")];
        if (!pages.length) return;
        const start = pages.map((page) => page.getBoundingClientRect().top);
        const release = CardSnapHold.shared.take();
        void tick().then(() => {
            release();
            if (this.source.top !== height || !root.isConnected) return;
            pages.forEach((page, index) => {
                const previous = this.glides.get(page);
                const elapsed = Number(previous?.animation.currentTime ?? 0);
                const velocity =
                    previous && elapsed < previous.curve.duration ? previous.curve.velocity(elapsed / 1000) : 0;
                previous?.animation.cancel();
                if (!page.isConnected || Timed.reducesMotion()) return;
                const top = page.getBoundingClientRect().top;
                const offset = (start[index] ?? top) - top;
                if (Math.abs(offset) < 0.5 && !velocity) return;
                const curve = SpringMotion.travel(tokens.chrome, -offset, velocity);
                const frames = Array.from({ length: 41 }, (_, sample) => {
                    const y = sample === 40 ? 0 : offset + curve.position((sample * curve.duration) / 40000);
                    return { translate: `0px ${y}px` };
                });
                const animation = page.animate(frames, { duration: curve.duration });
                const glide = { animation, curve };
                this.glides.set(page, glide);
                const forget = (): void => {
                    if (this.glides.get(page) === glide) this.glides.delete(page);
                };
                void animation.finished.then(forget, forget);
            });
        });
    }

    // #endregion
}

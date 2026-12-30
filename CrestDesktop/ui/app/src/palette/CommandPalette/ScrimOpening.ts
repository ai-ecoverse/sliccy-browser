import type { Attachment } from "svelte/attachments";
import { on } from "svelte/events";

import { PagePress } from "../../shell/PagePress";

/** The opening in the unseen scrim around an edited address, through which a first press reaches the page. */
export class ScrimOpening {
    // #region Static Variables

    /** The pages in front: a Peek's while one shows, or those of the window's cards. */
    private static readonly peek = ".peek-layer:not([inert]) .page-frame";
    private static readonly pages = ".page-frame:not([data-hidden], [inert] *)";

    /** What stands over a page, such as its find bar, which takes the press as the page does. */
    private static readonly overPages = ".page-card, .peek-card, .page-frame";

    // #endregion

    // #region Actions - Opening

    /** Opens the element over the pages in front, and calls `leave` for a press through it. */
    public static over(leave: () => void): Attachment<HTMLElement> {
        return (element) => {
            const peek = document.querySelectorAll<HTMLElement>(ScrimOpening.peek);
            const pages = peek.length ? peek : document.querySelectorAll<HTMLElement>(ScrimOpening.pages);
            const measure = (): void => {
                element.style.clipPath = ScrimOpening.path(element.getBoundingClientRect(), [...pages]);
            };
            measure();
            const observer = new ResizeObserver(measure);
            for (const watched of [element, ...pages]) observer.observe(watched);
            const release = PagePress.shared.follow(leave);
            const stop = on(
                document,
                "pointerdown",
                ({ target }) => {
                    if (target instanceof Element && target.closest(ScrimOpening.overPages)) leave();
                },
                { capture: true },
            );
            return () => {
                stop();
                release();
                observer.disconnect();
            };
        };
    }

    /** The whole of `area` but for `pages`. */
    private static path(area: DOMRect, pages: readonly HTMLElement[]): string {
        const boxes = pages.map((page) => page.getBoundingClientRect()).filter((box) => box.width && box.height);
        const rings = [area, ...boxes].map((box) => {
            const left = box.left - area.left;
            const top = box.top - area.top;
            return `M${left} ${top}h${box.width}v${box.height}h${-box.width}z`;
        });
        return `path(evenodd, "${rings.join("")}")`;
    }

    // #endregion
}

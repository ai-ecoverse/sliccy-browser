import { untrack } from "svelte";
import { SvelteMap } from "svelte/reactivity";

import { EngineStandInIcon } from "@crest/contracts";

// #region Types

/** What an image was drawn for: the tab's icon address, and a key that names the page and icon too. */
export interface TabIconSource {
    readonly key: string;
    readonly address: string;
}

/** An image a tab's page drew, as an object URL, with what it was drawn for. */
export interface DrawnTabIcon extends TabIconSource {
    readonly url: string;
}

// #endregion

/**
 * The images the window's tabs wear: the icon a page's engine last drew for
 * each tab, as an object URL, so a tab keeps its icon after its page unloads
 * for as long as the window runs (the icon store keeps it across launches),
 * and the marks bundled for tabs whose pages never load. Each window is its
 * own document, so the document keeps one.
 */
export class TabIconImages {
    // #region Static Variables

    /** The document's images. */
    public static readonly shared = new TabIconImages();

    // #endregion

    // #region Variables

    private readonly drawn: SvelteMap<string, DrawnTabIcon>;

    /**
     * Icons bundled for tabs whose pages never load, by tab: the Getting
     * Started practice's tabs wear the marks shipped for them, as a loaded
     * page would leave them, where the Mac's practice sets each tab's favicon.
     */
    public readonly bundled: Map<string, string>;

    // #endregion

    // #region Constructors

    private constructor() {
        this.drawn = new SvelteMap();
        this.bundled = new Map();
    }

    // #endregion

    // #region Actions - Reading

    /**
     * The icon the window last drew for `tabId`, or null, without asking its page
     * again. A view that reads it shows the icon once another draws it.
     */
    public static cached(tabId: string): string | null {
        const images = TabIconImages.shared;
        return images.bundled.get(tabId) ?? images.drawn.get(tabId)?.url ?? null;
    }

    /**
     * The image the window last drew for `tabId`, if it drew one. What draws the
     * images reads it without following them, so one drawing never starts another.
     */
    public drawnFor(tabId: string): DrawnTabIcon | undefined {
        return untrack(() => this.drawn.get(tabId));
    }

    /** Whether `image` is one an engine shows for a page until its site's own icon arrives. */
    public static async standsIn(image: Uint8Array): Promise<boolean> {
        const hash = await crypto.subtle.digest("SHA-256", image as Uint8Array<ArrayBuffer>);
        const digest = Array.from(new Uint8Array(hash), (byte) => byte.toString(16).padStart(2, "0")).join("");
        return EngineStandInIcon.all.some((icon) => icon.digest === digest);
    }

    // #endregion

    // #region Actions - Drawing

    /**
     * Wears `image` for `tabId`, drawn for `source`, answering its object URL. An
     * image another view of the same tab, such as a split's icon stack, may
     * still show stays valid; a tab's few images live as long as the window.
     */
    public adopt(tabId: string, source: TabIconSource, image: Uint8Array): string {
        const url = URL.createObjectURL(new Blob([image as Uint8Array<ArrayBuffer>], { type: "image/png" }));
        this.drawn.set(tabId, { ...source, url });
        return url;
    }

    // #endregion
}

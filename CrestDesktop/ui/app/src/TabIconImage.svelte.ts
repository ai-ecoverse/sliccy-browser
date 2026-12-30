import { PageIcon, PagePhase } from "@crest/contracts";

import { TabIconImages, type TabIconSource } from "./TabIconImages";
import type { TabIconInput } from "./TabIconPresentation.svelte";
import { TabIconStore } from "./TabIconStore";

/**
 * The icon a view of a tab shows: the image its page's engine decoded from
 * the site, asked again whenever the core records a new icon address for the
 * tab, or the engine finds another icon for the same one, as when the site's
 * own replaces the globe that stood in for it. Until its page draws one, a tab
 * shows the image it last wore for that address, from before a relaunch too.
 * The interface never loads a site's image itself; the engine loads it in the
 * page's own profile. Make it during the view's initialization.
 */
export class TabIconImage {
    // #region Variables

    private readonly input: TabIconInput;
    private readonly images: TabIconImages;
    private readonly store: TabIconStore;

    /**
     * Whether the tab's page has loaded. A restored tab already knows its
     * icon's address, so its page is asked as it opens, before its engine
     * holds the image; it is asked again once the page has loaded, since the
     * engine doesn't report an icon the tab has.
     */
    private readonly settled: boolean;

    /** How many icons the engine has found for the tab's page. */
    private readonly found: number;

    /** The icon as an object URL, or null while there is none. */
    public current: string | null;

    // #endregion

    // #region Constructors

    /** Shows the icon of the tab and page `input` names. */
    public constructor(input: TabIconInput) {
        this.input = input;
        this.images = TabIconImages.shared;
        this.store = TabIconStore.shared;
        this.current = $state(this.images.drawnFor(input.tab.id)?.url ?? null);
        this.settled = $derived.by(() => this.pageSettled());
        this.found = $derived.by(() => this.iconsFound());
        // A tab the window hasn't drawn an icon for yet wears the one it kept; a
        // view of a tab another view already drew takes that view's.
        $effect(() => this.wearKept());
        $effect(() => this.askPage());
    }

    // #endregion

    // #region Actions - Showing

    private pageSettled(): boolean {
        const { session, pageId } = this.input;
        if (!pageId) return false;
        void session.coreVersion;
        const page = session.core.state.pages.get(pageId);
        return page?.phase === PagePhase.live && !page.live.isLoading;
    }

    private iconsFound(): number {
        const { session, pageId } = this.input;
        void session.coreVersion;
        return pageId ? (session.core.state.pageIcons.get(pageId) ?? 0) : 0;
    }

    /**
     * Wears the image another view drew, or the one the store kept for the
     * icon's address, looking again as the tab's page comes or goes.
     */
    private wearKept(): (() => void) | undefined {
        const { session, tab } = this.input;
        void this.input.pageId;
        const tabId = tab.id;
        const iconAddress = tab.faviconUrl;
        const known = this.images.drawnFor(tabId);
        if (known) {
            this.current = known.url;
            return;
        }
        if (!session.shell || !iconAddress) return;
        let current = true;
        void this.kept(tabId, iconAddress).then((image) => {
            if (current) this.wearStored(tabId, iconAddress, image);
        });
        return (): void => {
            current = false;
        };
    }

    /** Wears the kept `image`, unless a view drew the tab's icon while the store looked. */
    private wearStored(tabId: string, iconAddress: string, image: Uint8Array | null): void {
        const drawn = this.images.drawnFor(tabId);
        if (drawn) {
            this.current = drawn.url;
            return;
        }
        if (image)
            this.current = this.images.adopt(tabId, { key: `stored|${iconAddress}`, address: iconAddress }, image);
    }

    /** The image the store kept for the tab, unless it only stood in for the site's own. */
    private async kept(tabId: string, iconAddress: string): Promise<Uint8Array | null> {
        const image = await this.store.stored(tabId, iconAddress);
        return image && !(await TabIconImages.standsIn(image)) ? image : null;
    }

    /**
     * Wears the `image` its page's engine holds, and keeps it across launches. What
     * stands in for the site's own icon is never kept, and never replaces an icon
     * the tab wears for the same address, as while its page reloads.
     */
    private async wearFound(
        tabId: string,
        source: TabIconSource,
        image: Uint8Array,
        isCurrent: () => boolean,
    ): Promise<void> {
        const standsIn = await TabIconImages.standsIn(image);
        if (!isCurrent() || (standsIn && this.images.drawnFor(tabId)?.address === source.address)) return;
        this.current = this.images.adopt(tabId, source, image);
        if (!standsIn) await this.store.keep(tabId, source.address, image);
    }

    /** Asks the tab's page's engine for the icon at its address, once for each page, address and icon found. */
    private askPage(): (() => void) | undefined {
        const { session, tab, pageId } = this.input;
        const tabId = tab.id;
        const iconAddress = tab.faviconUrl;
        void this.settled;
        const key = pageId && iconAddress ? `${pageId}|${iconAddress}|${this.found}` : null;
        // The page's engine answers: Chromium's binding inside Crest, or the development engine outside it.
        if (!(session.shell || session.engine) || !key || !pageId || !iconAddress) return;
        if (this.images.drawnFor(tabId)?.key === key) return;
        let current = true;
        session.core
            .request(PageIcon({ pageId }))
            .then((answer) => {
                if (!current || !answer.image || answer.image.length === 0) return;
                return this.wearFound(tabId, { key, address: iconAddress }, answer.image, () => current);
            })
            .catch(() => {});
        return (): void => {
            current = false;
        };
    }

    // #endregion
}

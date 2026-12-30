import { DesignTabPeekPose, PageIcon, PagePhase } from "@crest/contracts";

import type { Session } from "../Session";
import { TabIconImages } from "../TabIconImages";

/**
 * The icon of the site a Peek shows, for the tab the Peek opened from to show
 * over its own, as the Mac's `BrowserPeekIconFollower` finds it.
 *
 * A Peek of the tab's own site starts with the tab's icon. Any other shows
 * what its page's engine finds, never the image the engine shows until then,
 * and nothing once the page has finished loading without one for a while.
 */
export class PeekSiteIcon {
    // #region Variables

    private readonly pageId: string;
    private readonly sourceTabId: string;
    private readonly address: string;

    /** The site's icon as an object URL, or null until it is known. */
    public current = $state<string | null>(null);

    /** Whether the page came to rest without an icon. */
    public isMissing = $state(false);

    /** The image `current` shows, when the page's engine gave it. */
    private image: Uint8Array | null = null;
    /** The site whose icon `current` is, or that was found to have none. */
    private settledHost: string | null = null;
    /** The icons the engine had found when it was last asked. */
    private asked = 0;
    private wait: { readonly host: string; readonly timer: ReturnType<typeof setTimeout> } | null = null;
    private isDropped = false;

    // #endregion

    // #region Constructors

    /** The icon of the page `pageId`, opened for `address` from the tab `sourceTabId`. */
    public constructor(pageId: string, sourceTabId: string, address: string) {
        this.pageId = pageId;
        this.sourceTabId = sourceTabId;
        this.address = address;
    }

    // #endregion

    // #region Actions - Following

    /** Takes what the core knows of the page now; called again whenever that changes. */
    public follow(session: Session): void {
        const { pages, pageIcons } = session.state;
        const page = pages.get(this.pageId);
        const host = PeekSiteIcon.hostOf(page?.live.url ?? this.address);
        if (host !== this.settledHost) this.wearKnown(session, host);
        const found = pageIcons.get(this.pageId) ?? 0;
        if (found > this.asked) {
            this.asked = found;
            void this.ask(session, host);
        }
        const isLoaded = page?.phase === PagePhase.live && !page.live.isLoading;
        this.await(isLoaded && host !== this.settledHost ? host : null);
    }

    /** Has `tabId`, which kept the Peek's page, wear the icon from its first frame. */
    public hand(tabId: string, iconAddress: string | null): void {
        if (this.image && iconAddress) {
            const source = { key: `${this.pageId}|${iconAddress}`, address: iconAddress };
            TabIconImages.shared.adopt(tabId, source, this.image);
        }
    }

    /** Lets the image go once nothing shows it. */
    public drop(): void {
        this.isDropped = true;
        this.await(null);
        if (this.image && this.current) URL.revokeObjectURL(this.current);
        this.image = null;
    }

    /** Shows the tab's own icon while the Peek shows the tab's own site. */
    private wearKnown(session: Session, host: string): void {
        const known = TabIconImages.cached(this.sourceTabId);
        const spaces = session.state.workspaces.get(session.workspaceId)?.spaces;
        const source = [...(spaces?.values() ?? [])]
            .flatMap((space) => space.tabs)
            .find((tab) => tab.id === this.sourceTabId);
        if (known && source?.url && PeekSiteIcon.hostOf(source.url) === host) this.show(known, null, host);
    }

    /** Asks the page's engine for the icon it found, and shows it unless it only stands in for one. */
    private async ask(session: Session, host: string): Promise<void> {
        const answer = await session.core.request(PageIcon({ pageId: this.pageId })).catch(() => null);
        const image = answer?.image;
        if (!image || image.length === 0 || (await TabIconImages.standsIn(image))) return;
        const url = URL.createObjectURL(new Blob([image as Uint8Array<ArrayBuffer>], { type: "image/png" }));
        // The icon shown stays until the next can be drawn, so the card never empties between them.
        const picture = new Image();
        picture.src = url;
        const isDrawable = await picture.decode().then(
            () => true,
            () => false,
        );
        if (isDrawable && !this.isDropped) this.show(url, image, host);
        else URL.revokeObjectURL(url);
    }

    /** Gives the loaded page of `host` a while longer to find its icon, or stops waiting. */
    private await(host: string | null): void {
        if (this.wait?.host === (host ?? undefined)) return;
        if (this.wait) clearTimeout(this.wait.timer);
        this.wait = null;
        if (host === null) return;
        const timer = setTimeout(() => {
            this.wait = null;
            this.show(null, null, host);
        }, DesignTabPeekPose.iconWaitMilliseconds);
        this.wait = { host, timer };
    }

    private show(url: string | null, image: Uint8Array | null, host: string): void {
        const previous = this.image ? this.current : null;
        this.current = url;
        this.image = image;
        this.isMissing = url === null;
        this.settledHost = host;
        if (previous) URL.revokeObjectURL(previous);
        this.await(null);
    }

    // #endregion

    // #region Actions - Reading

    private static hostOf(address: string): string {
        return URL.parse(address)?.host ?? "";
    }

    // #endregion
}

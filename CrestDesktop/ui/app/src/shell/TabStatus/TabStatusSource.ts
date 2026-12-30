import type { BrandColor } from "@crest/contracts";
import type { CrestCore } from "@crest/core-client";

import { type Peek, WindowPeek } from "../WindowPeek.svelte";
import { type PageAudio, PageMediaSessions, type SpectrumListener } from "./PageMediaSessions.svelte";
import { PageTabSharing } from "./PageTabSharing.svelte";

/**
 * One tab's page as its status marks read it and act on it, as the Mac's
 * `BrowserTabStatusSource`: its media session, the tab sharing it takes part
 * in, its open Peek and its declared colour, read live each time, so a mark
 * follows the tab as it changes.
 */
export class TabStatusSource {
    // #region Variables

    private readonly core: CrestCore;
    private readonly pageId: string | null;
    private readonly spaceId: string | undefined;
    private readonly tabId: string | undefined;
    private readonly onShowPeek: (() => void) | undefined;

    /** Whether and how the tab's page is playing sound. */
    public get audio(): PageAudio | null {
        return this.pageId ? PageMediaSessions.shared.audio(this.pageId) : null;
    }

    /** Whether another page shares the tab's page. */
    public get isShared(): boolean {
        return this.pageId ? PageTabSharing.shared.isShared(this.pageId) : false;
    }

    /** Whether the tab's page shares another tab. */
    public get isSharing(): boolean {
        return this.pageId ? PageTabSharing.shared.isSharing(this.pageId) : false;
    }

    /** Whether the tab has an open Peek in this window. */
    public get hasOpenPeek(): boolean {
        return this.openPeek !== null;
    }

    /** The tab's open Peek in this window, or null. */
    public get openPeek(): Peek | null {
        return this.spaceId && this.tabId ? WindowPeek.openPeek(this.spaceId, this.tabId) : null;
    }

    /** The colour the tab's page declares for itself. */
    public get siteTheme(): BrandColor | null {
        return this.pageId ? PageMediaSessions.shared.theme(this.pageId) : null;
    }

    // #endregion

    // #region Constructors

    /** The tab and its page `pageId`, whose engine `core` reaches. */
    public constructor(
        core: CrestCore,
        pageId: string | null,
        spaceId?: string,
        tabId?: string,
        onShowPeek?: () => void,
    ) {
        this.core = core;
        this.pageId = pageId;
        this.spaceId = spaceId;
        this.tabId = tabId;
        this.onShowPeek = onShowPeek;
    }

    // #endregion

    // #region Actions - Page

    /** Mutes or unmutes the sound the tab's page plays. */
    public setMuted(muted: boolean): void {
        if (this.pageId) PageMediaSessions.shared.setMuted(this.core, this.pageId, muted);
    }

    /** Stops every tab sharing the tab's page takes part in. */
    public stopSharing(): void {
        if (this.pageId) PageTabSharing.shared.stop(this.core, this.pageId);
    }

    /** Selects the originating tab so its open Peek comes into view. */
    public showPeek(): void {
        this.onShowPeek?.();
    }

    /** Hears the engine's measure of the page's sound until the answer is called. */
    public listen(listener: SpectrumListener): () => void {
        return this.pageId ? PageMediaSessions.shared.listen(this.core, this.pageId, listener) : () => undefined;
    }

    // #endregion
}

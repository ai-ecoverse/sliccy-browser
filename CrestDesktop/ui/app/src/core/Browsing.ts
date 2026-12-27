import {
    type AnswerOfPageRequest,
    type Change,
    OpenTab,
    type PageRequest,
    type PageState,
    ReloadPage,
    StepHistory,
    StopLoading,
    TabOpening,
    TabPlacement,
} from "@crest/contracts";

import type { Session } from "../Session";
import { SpaceAccess } from "../spaces/SpaceAccess";

/**
 * What a person does with the window's pages and tabs. History moves and tab
 * changes are the core's intents; reload and stop are the page's engine's own
 * view work, asked of it directly.
 */
export class Browsing {
    // #region Variables

    private readonly session: Session;

    /** The Space this window currently shows. */
    public get shownSpaceId(): string | null {
        return this.session.state.windows.get(this.session.windowId)?.shownSpaceId ?? null;
    }

    // #endregion

    // #region Constructors

    /** The pages and tabs of `session`'s window. */
    public constructor(session: Session) {
        this.session = session;
    }

    // #endregion

    // #region Actions - Access

    /** Whether `page` stands in a locked Space, which shows none of its pages, so nothing acts on it. */
    public hides(page: PageState): boolean {
        const { core, coreVersion, state } = this.session;
        void coreVersion;
        const space = state.workspaces.get(page.workspaceId)?.spaces.get(page.spaceId);
        return space !== undefined && SpaceAccess.shared.isLocked(core, space);
    }

    // #endregion

    // #region Actions - History

    /** Goes one entry back in `pageId`'s history. */
    public back(pageId: string): Promise<readonly Change[]> {
        return this.session.core.send(StepHistory({ pageId, offset: -1 }));
    }

    /** Goes one entry forward in `pageId`'s history. */
    public forward(pageId: string): Promise<readonly Change[]> {
        return this.session.core.send(StepHistory({ pageId, offset: 1 }));
    }

    // #endregion

    // #region Actions - Loading

    /** Loads `pageId` again, from the network rather than its cache when `bypassesCache`. */
    public reload(pageId: string, bypassesCache = false): Promise<AnswerOfPageRequest<PageRequest> | boolean> {
        return this.direct(ReloadPage({ pageId, bypassesCache }));
    }

    /** Stops `pageId` loading. */
    public stop(pageId: string): Promise<AnswerOfPageRequest<PageRequest> | boolean> {
        return this.direct(StopLoading({ pageId }));
    }

    /** View work only Crest's Chromium carries; the development engine has none. */
    private direct(request: PageRequest): Promise<AnswerOfPageRequest<PageRequest> | boolean> {
        return this.session.shell ? this.session.core.request(request) : Promise.resolve(false);
    }

    // #endregion

    // #region Actions - Tabs

    /** Opens a link from Crest in a new, shown tab, as the Mac's openNewTab does. */
    public openLink(address: string): void {
        const spaceId = this.shownSpaceId;
        if (!spaceId) return;
        void this.session.core.sendQuietly(
            OpenTab({
                workspaceId: this.session.workspaceId,
                windowId: this.session.windowId,
                spaceId,
                tabId: crypto.randomUUID(),
                content: { address, view: null, title: null },
                placement: TabPlacement.current,
                afterTabId: null,
                shows: true,
                opening: TabOpening.link,
            }),
        );
    }

    // #endregion
}

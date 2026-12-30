import { untrack } from "svelte";

import { MovePageToWindow, PagePhase, type PageState, ReleasePage } from "@crest/contracts";

import type { Session } from "../Session";
import { SpaceAccess } from "../spaces/SpaceAccess";
import { SpaceCards } from "./SpaceCards";
import { WindowFrameState } from "./WindowFrameState";
import type { WindowSpaceState } from "./WindowSpaceState.svelte";

/** Gives one window the live page, as BrowserPageRuntimeStore does on the Mac. */
export class WindowPagePlacement {
    // #region Variables

    private readonly projection: WindowSpaceState;

    private readonly selection = $derived.by(() => [this.projection.space?.id, ...this.projection.shownCards].join());
    private readonly active = $derived.by(() => {
        const shell = this.projection.session.shell;
        return !!shell && WindowFrameState.frameOf(shell).active;
    });

    // #endregion

    // #region Constructors

    public constructor(projection: WindowSpaceState) {
        this.projection = projection;
        $effect(() => {
            const { session, shownSpaceLocked } = projection;
            const shell = session.shell;
            if (!shell || !session.role.savesWindow || shownSpaceLocked || session.closing.current) return;
            if (!this.active) return;
            void this.selection;
            untrack(() => {
                for (const tabId of projection.shownCards) {
                    const page = projection.pageFor(tabId);
                    if (page?.phase === PagePhase.live && page.windowId !== session.windowId)
                        this.take(page.id, () => shell.frame.active);
                }
            });
        });
        $effect(() => {
            const { session, shownCards, shownSpaceLocked } = projection;
            if (!session.shell || !session.role.savesWindow || shownSpaceLocked || session.closing.current) return;
            for (const tabId of shownCards) {
                const page = projection.pageFor(tabId);
                if (page?.phase !== PagePhase.live || page.windowId === session.windowId) continue;
                if (!WindowPagePlacement.shows(session, page, page.windowId))
                    untrack(() => this.take(page.id, () => false));
            }
        });
    }

    // #endregion

    // #region Actions - Claiming

    /** Claims a page without reloading it, keeping both windows' tab selections. */
    public claim(pageId: string): void {
        this.take(pageId, () => true);
    }

    private take(pageId: string, canTake: () => boolean): void {
        const { session } = this.projection;
        // A claimant and a closing window share this lock across their shell documents.
        void navigator.locks
            .request(pageId, async () => {
                const page = session.core.state.pages.get(pageId);
                if (!page || page.windowId === session.windowId || session.closing.current) return;
                if (WindowPagePlacement.shows(session, page, page.windowId) && !canTake()) return;
                await WindowPagePlacement.move(session, page, session.windowId);
            })
            .catch(() => undefined);
    }

    /**
     * Hands a closing window's page to another window, one that shows its tab before one that only keeps it loaded, or
     * releases it, under the same ownership lock a competing claimant needs.
     */
    public static async releaseOnClose(session: Session, pageId: string, stack: readonly string[]): Promise<void> {
        const { core, windowId } = session;
        await navigator.locks.request(pageId, async () => {
            const page = core.state.pages.get(pageId);
            if (page?.windowId !== windowId) return;
            if (page.phase === PagePhase.live && page.tabId && page.workspaceId === session.workspaceId) {
                const others = stack.filter((destination) => destination !== windowId);
                const showing = others.filter((destination) => WindowPagePlacement.shows(session, page, destination));
                for (const destination of new Set([...showing, ...others])) {
                    if (!(await WindowPagePlacement.move(session, page, destination))) continue;
                    if (!showing.includes(destination)) await WindowPagePlacement.keepInUse(session, destination);
                    return;
                }
            }
            if (core.state.pages.get(pageId)?.windowId === windowId)
                await core.send(ReleasePage({ pageId, keepsState: false }));
        });
    }

    /** The engine takes a page that arrives for the one in use, so the page the window shows is selected again. */
    private static async keepInUse(session: Session, windowId: string): Promise<void> {
        const { core } = session;
        const window = core.state.windows.get(windowId);
        const tabId = window?.shownTabs.find((entry) => entry.spaceId === window.shownSpaceId)?.tabId;
        const shown = [...core.state.pages.values()].find((page) => page.tabId === tabId && page.windowId === windowId);
        if (tabId && shown) await core.request(MovePageToWindow({ pageId: shown.id, windowId })).catch(() => false);
    }

    private static shows(session: Session, page: PageState, windowId: string | null): boolean {
        return windowId !== null && WindowPagePlacement.destination(session, page, windowId) !== null;
    }

    private static destination(session: Session, page: PageState, windowId: string): string | null {
        const window = session.state.windows.get(windowId);
        if (!window || !page.tabId || window.workspaceId !== page.workspaceId) return null;
        const spaces = session.state.workspaces.get(window.workspaceId)?.spaces;
        const space = spaces?.get(window.shownSpaceId);
        const source = spaces?.get(page.spaceId);
        if (!space || source?.profileId !== space.profileId || SpaceAccess.shared.isLocked(session.core, space))
            return null;
        const shown = window.shownTabs.find((entry) => entry.spaceId === space.id)?.tabId ?? null;
        return SpaceCards.inSpace(window, space.id, shown).tabIds.includes(page.tabId) ? space.id : null;
    }

    private static async move(session: Session, page: PageState, windowId: string): Promise<boolean> {
        const { core, shell } = session;
        if (!shell || !page.windowId || page.phase !== PagePhase.live) return false;
        try {
            await core.handoffPage(shell, page.id, page.windowId, windowId);
            return true;
        } catch {
            return core.state.pages.get(page.id)?.windowId === windowId;
        }
    }

    // #endregion
}

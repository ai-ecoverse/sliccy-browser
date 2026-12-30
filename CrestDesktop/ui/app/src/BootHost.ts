import { type AppConfiguration, type Change, ShowStartPage } from "@crest/contracts";
import { CoreRejection, type CrestCore, type ShellTransport, type ShellUpdateSettings } from "@crest/core-client";

import type { ComparisonGuests } from "./comparison/ComparisonGuests";
import type { DevEngine } from "./dev-engine/DevEngine";
import type { QuickWindowRequest } from "./quick-window/QuickWindowRequest";
import type { HeldLaunch, Session } from "./Session";
import type { WindowRole } from "./WindowRole";

/**
 * What a window starts in: Crest's Chromium, whose shell hosts the core and
 * whose binding is the engine (`ShellBootHost`), or a host of the development
 * bridge outside it. `BrowserBoot` starts every window by the same steps, and
 * the host answers those that differ.
 */
export abstract class BootHost {
    // #region Variables

    /** What the window does as the kind of window it is. */
    public readonly role: WindowRole;

    /** The identity the host knows the window by, which a launch's window changes for the one it was saved by. */
    public shellWindowId: string;

    /** The core's window: this one, or for a Quick Window the browser window its pages open beside. */
    public windowId: string;

    /** Set once the window is closing, when it opens no more pages. */
    public readonly closing: { current: boolean };

    /** What a Quick Window shows; null for any other window. */
    public get quick(): QuickWindowRequest | null {
        return null;
    }

    /** The running build's installer metadata, when packaged, once the workspace is open. */
    public get installedBuild(): ShellUpdateSettings | null {
        return null;
    }

    /** The development engine whose frames the window shows, if it runs over one. */
    public get engine(): DevEngine | null {
        return null;
    }

    /** The comparison host's guest pages, if it hosts the window. */
    public get guests(): ComparisonGuests | null {
        return null;
    }

    // #endregion

    // #region Constructors

    protected constructor(role: WindowRole, shellWindowId: string, windowId: string = shellWindowId) {
        this.role = role;
        this.shellWindowId = shellWindowId;
        this.windowId = windowId;
        this.closing = { current: false };
    }

    // #endregion

    // #region Abstract Methods

    /** The native transport, or null outside Crest's Chromium. */
    public abstract readonly shell: ShellTransport | null;

    /** Whether the core saves the window for the next launch. */
    public abstract readonly savesWindow: boolean;

    /** Whether this start restores the device's search catalog, as a launch does before any window shows. */
    public abstract readonly restoresSearchCatalog: boolean;

    /** Starts the core this host reaches, with the host's engine registered. */
    public abstract startCore(configuration: AppConfiguration): Promise<CrestCore>;

    /** Opens the workspace the window browses and answers what the core published. */
    public abstract openWorkspace(core: CrestCore): Promise<readonly Change[]>;

    /** The launch first-run Setup holds back from this window, or null once every window a launch opens may open. */
    public abstract claimLaunch(core: CrestCore): Promise<HeldLaunch | null>;

    /** Finishes opening the core's window, which starts on a Start Page where this start asks for one. */
    public abstract windowOpened(core: CrestCore, workspaceId: string): Promise<void>;

    // #endregion

    // #region Actions - Starting

    /** Prepares the host once the workspace is open. */
    public workspaceOpened(_core: CrestCore): Promise<void> {
        return Promise.resolve();
    }

    /** Whether the window shows at all, which it does unless something else took its launch. */
    public presentsWindow(_core: CrestCore, _workspaceId: string): Promise<boolean> {
        return Promise.resolve(true);
    }

    /** The workspace the window browses once `workspaceId` is open. */
    public browsedWorkspace(_core: CrestCore, workspaceId: string): Promise<string> {
        return Promise.resolve(workspaceId);
    }

    /** Starts what runs beside the window. */
    public startServices(_core: CrestCore): void {}

    /** The window is ready to draw its first frame. */
    public readyToPresent(): void {}

    /** The window's session is made. */
    public sessionMade(_session: Session): void {}

    /** The start failed with `error`, which the window shows after this. */
    public failed(_error: unknown): Promise<void> {
        return Promise.resolve();
    }

    /** Stops a start whose window closed meanwhile. */
    public requireOpenFrame(): void {
        if (this.closing.current) throw new Error("The window closed during startup.");
    }

    /** Opens the window’s Start Page if the core permits it. */
    protected async showStartPage(
        core: CrestCore,
        workspaceId: string,
        { outsideSplits = false }: { outsideSplits?: boolean } = {},
    ): Promise<void> {
        const { windowId } = this;
        const spaceId = core.state.windows.get(windowId)?.shownSpaceId;
        if (!spaceId) return;
        await core
            .send(
                ShowStartPage({
                    workspaceId,
                    windowId,
                    spaceId,
                    tabId: crypto.randomUUID(),
                    outsideSplits,
                    placesAsNewTab: false,
                }),
            )
            .catch((error: unknown) => {
                if (!(error instanceof CoreRejection)) throw error;
            });
    }

    // #endregion
}

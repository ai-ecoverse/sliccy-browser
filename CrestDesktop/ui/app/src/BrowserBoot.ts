import {
    AdoptDeviceAppearance,
    AdoptDeviceLayout,
    type AppConfiguration,
    CatchUp,
    DevicePlatform,
    FilterListsChanged,
    GetFilterLists,
    GetSiteContentBlocking,
    LookTiles,
    NativeView,
    OpenWindow,
    ReportLayoutDirection,
    RestoreSearchCatalog,
    SiteContentBlockingChanged,
    WindowChromeLabel,
} from "@crest/contracts";
import { type CrestCore, ShellTransport } from "@crest/core-client";

import { LegacyAppearance } from "./appearance/LegacyAppearance";
import { WindowAppearance } from "./appearance/WindowAppearance.svelte";
import type { BootHost } from "./BootHost";
import { AnswerRefreshCheck } from "./core/AnswerRefreshCheck";
import { HeldAnswer } from "./core/HeldAnswer.svelte";
import { OpenedWorkspace } from "./core/OpenedWorkspace";
import { ReadingDirection } from "./core/ReadingDirection";
import type { LibraryPreparation } from "./recovery/LibraryPreparation.svelte";
import { type HeldLaunch, Session, type SessionCatalogs } from "./Session";
import { SettingsDestinations } from "./settings/SettingsDestinations";
import { FaviconColorReader } from "./shell/Sidebar/FaviconColorReader";
import { ShellBootHost } from "./ShellBootHost";
import { SpacePaints } from "./spaces/SpacePaints.svelte";

/**
 * Starts the core and opens this window onto a workspace, in the host the
 * document is in (`BootHost`): Crest's Chromium in the product, and in a
 * development or comparison build an ordinary browser or the comparison host
 * as well.
 */
export class BrowserBoot {
    // #region Variables

    /** The interface runs on Windows, whose keys and rules the core keeps apart from the Mac's. */
    private readonly configuration: AppConfiguration = {
        storageDirectory: null,
        platform: DevicePlatform.windows,
        importNames: null,
        languages: [navigator.language],
        filterResourcesUrl: null,
        opensSeveralWindows: true,
    };

    private readonly preparation: LibraryPreparation;

    // #endregion

    // #region Constructors

    /** A start that has `preparation` say the library is being prepared if the core takes long to open it. */
    public constructor(preparation: LibraryPreparation) {
        this.preparation = preparation;
    }

    // #endregion

    // #region Actions - Starting

    /** Opens the core, the workspace, and the window’s first presentation. */
    public async start(): Promise<Session | null> {
        const host = await this.connect();
        try {
            return await this.open(host);
        } catch (error) {
            await host.failed(error);
            throw error;
        }
    }

    /**
     * The host this document is in. A product build runs only inside Crest's
     * Chromium, so its bundle leaves the other hosts and their engines out.
     */
    private async connect(): Promise<BootHost> {
        if (!__CREST_PRODUCT__) {
            const { ComparisonBootHost } = await import("./comparison/ComparisonBootHost");
            if (ComparisonBootHost.isHere) return new ComparisonBootHost();
            const { DevelopmentBootHost } = await import("./dev-engine/DevelopmentBootHost");
            if (!ShellTransport.available()) return new DevelopmentBootHost();
        }
        return ShellBootHost.connect();
    }

    /**
     * The steps every window starts by, in the order they depend on: a launch
     * that only opens Quick Windows ends before this window claims it, and
     * Setup is held before the core's window would open.
     */
    private async open(host: BootHost): Promise<Session | null> {
        const core = await this.preparation.during(() => host.startCore(this.configuration));
        const openedWorkspaceId = await this.openWorkspace(host, core);
        const appearance = await this.adoptAppearance(core);
        // The default ← and → keys go the way the window reads.
        await core.send(ReportLayoutDirection({ direction: ReadingDirection.current }));
        if (host.restoresSearchCatalog) await this.restoreSearchCatalog(core);
        await this.catchUp(host, core);
        if (!(await host.presentsWindow(core, openedWorkspaceId))) return null;
        const catalogs = this.askCatalogs(host, core);
        const setup: { current: HeldLaunch | null } = { current: await host.claimLaunch(core) };
        host.requireOpenFrame();
        const workspaceId = await host.browsedWorkspace(core, openedWorkspaceId);
        if (!setup.current) await this.openWindow(host, core, workspaceId);
        host.requireOpenFrame();
        host.startServices(core);
        const paints = await this.prepareFirstFrame(host, core, appearance, workspaceId);
        host.readyToPresent();
        host.requireOpenFrame();
        const session = new Session({
            core,
            installedBuild: host.installedBuild,
            platform: this.configuration.platform,
            appearance,
            faviconColors: new FaviconColorReader(core),
            paints,
            engine: host.engine,
            guests: host.guests,
            shell: host.shell,
            workspaceId,
            windowId: host.windowId,
            role: host.role,
            shellWindowId: host.shellWindowId,
            quick: host.quick,
            closing: host.closing,
            setup,
            catalogs,
        });
        host.sessionMade(session);
        if (setup.current || this.restoresSettings(session)) await session.catalogs;
        return session;
    }

    // #endregion

    // #region Actions - Steps

    /** Opens the host's workspace and answers its identity. */
    private async openWorkspace(host: BootHost, core: CrestCore): Promise<string> {
        const workspace = new OpenedWorkspace().firstIn(await host.openWorkspace(core));
        if (!workspace) throw new Error(WindowChromeLabel.workspaceNotOpened.text);
        await host.workspaceOpened(core);
        return workspace.workspaceId;
    }

    /** Carries any legacy desktop appearance keys once and receives the device's appearance from the core. */
    private async adoptAppearance(core: CrestCore): Promise<WindowAppearance> {
        await core.send(AdoptDeviceAppearance({ legacy: new LegacyAppearance(localStorage).read() }));
        await core.send(AdoptDeviceLayout());
        return new WindowAppearance(core);
    }

    /**
     * Restores the search catalog for the person's language and region once
     * the session that keeps the device's preferences is open, as the Mac's
     * launch does before any window shows.
     */
    private async restoreSearchCatalog(core: CrestCore): Promise<void> {
        const locale = new Intl.Locale(navigator.language);
        await core.send(RestoreSearchCatalog({ language: locale.language, region: locale.region ?? null }));
    }

    /**
     * Reads the state again after the startup intents. Applies catch-up as
     * soon as it answers so a later change can take effect while the other
     * reads finish.
     */
    private async catchUp(host: BootHost, core: CrestCore): Promise<void> {
        const privateWorkspaceId = host.quick?.isPrivate ? host.quick.workspaceId : null;
        const [, lists, sites] = await Promise.all([
            core.query(CatchUp({ privateWorkspaceId })).then(({ changes }) => core.state.apply(changes)),
            core.query(GetFilterLists()),
            core.query(GetSiteContentBlocking()),
        ]);
        core.state.apply([FilterListsChanged({ lists }), SiteContentBlockingChanged({ sites })]);
    }

    /**
     * Asks for the catalogs Settings and Setup each present whole. An ordinary
     * browsing window has no use for these answers until one of them opens.
     */
    private askCatalogs(host: BootHost, core: CrestCore): Promise<SessionCatalogs> {
        const isDevelopment = host.shell === null;
        const settings = new SettingsDestinations(core, isDevelopment);
        const looks = HeldAnswer.ask(core, LookTiles(), new AnswerRefreshCheck(core, isDevelopment));
        const catalogs = Promise.all([settings.ready, looks]).then(([, lookTiles]) => ({ settings, looks: lookTiles }));
        // A restored surface awaits these in boot. Otherwise the mounted
        // window reports a preparation failure when it takes over the session.
        void catalogs.catch(() => undefined);
        return catalogs;
    }

    /**
     * Opens the core's window, for a window that is one of the core's own.
     * Crest's own browser windows are saved windows, which the next launch
     * reopens as they were; the private window and a development window start
     * afresh and are never remembered.
     */
    private async openWindow(host: BootHost, core: CrestCore, workspaceId: string): Promise<void> {
        if (!host.role.opensCoreWindow || host.role.borrowsSpace) return;
        await core.send(
            OpenWindow({
                windowId: host.windowId,
                workspaceId,
                saved: host.savesWindow,
                copyingWindowId: null,
                showingSpaceId: null,
                showingTabs: [],
                restoresTabs: host.savesWindow,
            }),
        );
        await host.windowOpened(core, workspaceId);
    }

    /**
     * Waits for every answer the window's first frame is drawn from: whatever
     * the window must not draw without belongs here. A window that dims Space
     * colors in the dark draws that frame with the dimmed paints in.
     */
    private async prepareFirstFrame(
        host: BootHost,
        core: CrestCore,
        appearance: WindowAppearance,
        workspaceId: string,
    ): Promise<SpacePaints> {
        const paints = new SpacePaints({ core, shell: host.shell, appearance, workspaceId });
        await paints.whenReady();
        return paints;
    }

    private restoresSettings(session: Session): boolean {
        const { core, workspaceId, windowId } = session;
        const window = core.state.windows.get(windowId);
        if (!window) return false;
        const workspace = core.state.workspaces.get(workspaceId);
        return (
            window.cards.some((cards) =>
                workspace?.spaces
                    .get(cards.spaceId)
                    ?.tabs.some((tab) => tab.nativeView === NativeView.settings && cards.tabIds.includes(tab.id)),
            ) ||
            window.shownTabs.some((shown) =>
                workspace?.spaces
                    .get(shown.spaceId)
                    ?.tabs.some((tab) => tab.id === shown.tabId && tab.nativeView === NativeView.settings),
            )
        );
    }

    // #endregion

    // #region Actions - Held launch

    /**
     * Opens the windows a launch held for Setup once Setup has finished: this
     * window, on the Space Setup finished on, and the others behind it, as the
     * Mac opens the held launch on Setup's frame, not on the startup choice.
     */
    public static async openHeldLaunch(session: Session, showingSpaceId: string | null): Promise<void> {
        const held = session.setup.current;
        if (!held) return;
        // Crest's own window is a saved window; a development window, whose
        // workspace keeps nothing, starts afresh as it does without Setup.
        await session.core.send(
            OpenWindow({
                windowId: session.windowId,
                workspaceId: session.workspaceId,
                saved: session.shell !== null,
                copyingWindowId: null,
                showingSpaceId,
                showingTabs: [],
                restoresTabs: true,
            }),
        );
        if (session.shell) {
            await session.shell.browserReady();
            await ShellBootHost.reopenLaunchWindows(session.shell, held.plan);
        }
        session.setup.current = null;
    }

    // #endregion
}

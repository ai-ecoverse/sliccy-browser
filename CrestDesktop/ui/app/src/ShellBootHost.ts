import {
    AdoptLegacySession,
    AdoptSetupCompletion,
    type AppConfiguration,
    BeginReopeningPages,
    CatchUp,
    type Change,
    DevicePlatform,
    EngineCapability,
    EngineKind,
    LaunchEnvironmentStatics,
    LaunchPlan,
    type LaunchWindowPlan,
    LaunchWindows,
    NoteLaunchRelease,
    OpenBorrowedWindow,
    OpenPrivateWindowWorkspace,
    OpenWorkspace,
    PageSpellingAtLaunch,
    ReopenTabs,
    StartupBehavior,
    WindowChromeLabel,
} from "@crest/contracts";
import {
    CoreRejection,
    CrestCore,
    type ShellBlankWindow,
    type ShellHello,
    ShellTransport,
    type ShellUpdateSettings,
} from "@crest/core-client";

import { BootHost } from "./BootHost";
import { OpenedWorkspace } from "./core/OpenedWorkspace";
import { FilterListUpdater } from "./FilterListUpdater";
import { LaunchSessionRejection } from "./LaunchSessionRejection";
import { QuickWindowRequest } from "./quick-window/QuickWindowRequest";
import { StandaloneQuickLaunch } from "./quick-window/StandaloneQuickLaunch";
import { SessionStartupFailure } from "./recovery/SessionStartupFailure";
import type { HeldLaunch, Session } from "./Session";
import { QuitPreparation } from "./shell/QuitPreparation";
import { TouchpadPhases } from "./spaces/TouchpadPhases";
import { SoftwareUpdates } from "./updates/SoftwareUpdates.svelte";
import { WindowClosing } from "./WindowClosing";
import { WindowRole } from "./WindowRole";

/** A window inside Crest's Chromium, whose shell hosts the core and whose binding is the engine. */
export class ShellBootHost extends BootHost {
    // #region Static Variables

    /** The empty-session refusal, which has no structural fields or generated visitor. */
    private static readonly noStoredSession = new LaunchSessionRejection();

    /** What Chromium does in Crest, as the Mac registers it, less what Windows cannot back yet. */
    private static readonly chromiumCapabilities = [
        EngineCapability.pages,
        EngineCapability.navigation,
        EngineCapability.find,
        EngineCapability.zoom,
        EngineCapability.interactionState,
        EngineCapability.pageResidency,
        EngineCapability.workspaceProfiles,
        EngineCapability.workspaceTransfer,
        EngineCapability.profileDeletion,
        EngineCapability.beforeUnload,
        EngineCapability.downloads,
        EngineCapability.permissions,
        EngineCapability.viewportCapture,
        EngineCapability.inspector,
        EngineCapability.internalPages,
        EngineCapability.fullPageCapture,
        EngineCapability.pdf,
        EngineCapability.webArchive,
        EngineCapability.print,
        EngineCapability.localFiles,
        EngineCapability.extensions,
        EngineCapability.popups,
        EngineCapability.featureFlags,
        EngineCapability.audioSpectrum,
        EngineCapability.contentBlocking,
        EngineCapability.reader,
    ];

    // #endregion

    // #region Variables

    public readonly shell: ShellTransport;
    public readonly savesWindow: boolean;

    private readonly hello: ShellHello;
    private readonly request: QuickWindowRequest | null;
    private readonly blank: ShellBlankWindow | null;

    /** Whether this is the window a launch opens before the core names the saved window it is. */
    private readonly launches: boolean;

    private build: ShellUpdateSettings | null = null;
    private createdSession = false;
    private privateCore: CrestCore | null = null;
    private borrowedCore: Promise<CrestCore> | null = null;

    public get restoresSearchCatalog(): boolean {
        return this.launches;
    }

    public override get quick(): QuickWindowRequest | null {
        return this.request;
    }

    public override get installedBuild(): ShellUpdateSettings | null {
        return this.build;
    }

    // #endregion

    // #region Constructors

    private constructor(shell: ShellTransport, hello: ShellHello) {
        const request = QuickWindowRequest.read(hello.quick);
        const role = WindowRole.of(hello.kind);
        const shellWindowId = hello.window.toLowerCase();
        // A Quick Window opens its pages as the browser window it opens beside.
        super(role, shellWindowId, role.opensCoreWindow ? shellWindowId : (request?.windowId ?? shellWindowId));
        this.shell = shell;
        this.savesWindow = role.savesWindow;
        this.hello = hello;
        this.request = request;
        this.blank = hello.blank;
        this.launches = role.isInWindowStack && (hello.launch ?? false);
        if (!role.isInWindowStack) shell.onCloseRequested = () => void this.closeTransientFrame();
    }

    // #endregion

    // #region Actions - Connecting

    /** Greets the shell, which says what window this is. */
    public static async connect(): Promise<ShellBootHost> {
        const shell = new ShellTransport();
        return new ShellBootHost(shell, await shell.hello());
    }

    public async startCore(shared: AppConfiguration): Promise<CrestCore> {
        const { shell, hello, role } = this;
        if (!role.opensCoreWindow && !this.request)
            throw new Error("The shell opened a Quick Window with nothing to show.");
        // A touchpad's swipes between Spaces follow its own phases where the engine sends them.
        if (hello.wheelPhases) {
            TouchpadPhases.shared.available = true;
            shell.onWheel = (wheel) => TouchpadPhases.shared.emit(wheel);
        }
        // The core keeps the session in the engine's own profile folder, apart
        // from Chromium's profiles. A session it can't open stops the launch
        // at the recovery view, as the Mac's does.
        const configuration = { ...shared, storageDirectory: `${hello.userData}\\Crest` };
        let core: CrestCore;
        try {
            const starting = CrestCore.start(shell, configuration);
            if (this.blank) this.borrowedCore = starting;
            core = await starting;
        } catch (error: unknown) {
            throw SessionStartupFailure.of(error, shell, configuration);
        }
        await core.registerNativeEngine({
            kind: EngineKind.chromium,
            capabilities: ShellBootHost.chromiumCapabilities,
            isDefault: true,
        });
        this.requireOpenFrame();
        if (role.workspaceKind.isPrivate) this.privateCore = core;
        return core;
    }

    // #endregion

    // #region Actions - Workspaces

    public async openWorkspace(core: CrestCore): Promise<readonly Change[]> {
        const { quick } = this;
        if (quick?.isPrivate) return (await core.query(CatchUp({ privateWorkspaceId: quick.workspaceId }))).changes;
        if (this.privateCore) return core.send(OpenPrivateWindowWorkspace({ windowId: this.windowId }));
        return this.openStoredWorkspace(core);
    }

    /**
     * Opens the workspace a window shows. The session the core keeps in its file
     * opens as it was saved; a file that holds none yet, on a first launch, first
     * takes the session a first install starts with, as the Mac's first launch
     * does when it has no earlier release to carry over.
     */
    private async openStoredWorkspace(core: CrestCore): Promise<readonly Change[]> {
        const stored = OpenWorkspace({ kind: this.role.workspaceKind, seed: null });
        try {
            return await core.send(stored);
        } catch (error) {
            if (!(error instanceof CoreRejection) || !ShellBootHost.noStoredSession.respond(error.rejection))
                throw error;
            await core.send(
                AdoptLegacySession({
                    installed: { core: null, wholeGraph: null, history: [], journal: null },
                    seed: null,
                }),
            );
            this.createdSession = true;
            return core.send(stored);
        }
    }

    public override async workspaceOpened(core: CrestCore): Promise<void> {
        const { shell } = this;
        await shell.configurePageSpelling(await core.query(PageSpellingAtLaunch()));
        if (this.role.isInWindowStack) this.build = await shell.updateSettings().catch(() => null);
        if (!this.launches) return;
        // Only a session this launch had to create meets first-run Setup: Windows
        // had no Setup before, so a session it already kept counts as set up. The
        // core adopts this once for the device, and keeps what Setup decides after.
        await core.send(AdoptSetupCompletion({ completed: !this.createdSession }));
        void core
            .sendQuietly(NoteLaunchRelease({ version: this.build?.version ?? __CREST_VERSION__ }))
            .catch(() => false);
    }

    /** A Quick Window browses the workspace of the page it came from, and a blank window one borrowed from a Space. */
    public override async browsedWorkspace(core: CrestCore, workspaceId: string): Promise<string> {
        if (!this.blank) return this.quick?.workspaceId ?? workspaceId;
        const opened = await core.send(OpenBorrowedWindow({ windowId: this.windowId, workspaceId, ...this.blank }));
        const borrowed = new OpenedWorkspace().firstIn(opened);
        if (!borrowed) throw new Error(WindowChromeLabel.workspaceNotOpened.text);
        return borrowed.workspaceId;
    }

    // #endregion

    // #region Actions - Window launch

    /** A launch that only hands Crest a link opens a Quick Window in this window's place. */
    public override async presentsWindow(core: CrestCore, workspaceId: string): Promise<boolean> {
        if (!this.hello.defersBrowser) return true;
        if (await new StandaloneQuickLaunch(this.shell, core, workspaceId).open()) return false;
        await this.shell.showDeferredBrowser();
        return true;
    }

    /**
     * The launch's window takes the identity the core saved its frontmost
     * window by. First-run Setup holds the launch's windows back, as the Mac
     * opens only Setup's: this window shows Setup, and the windows open once it
     * finishes.
     */
    public async claimLaunch(core: CrestCore): Promise<HeldLaunch | null> {
        const { shell } = this;
        let held: HeldLaunch | null = null;
        if (this.launches) {
            const plan = await core.query(LaunchWindows({ environment: LaunchEnvironmentStatics.installed }));
            await shell.adoptWindow(plan.startupWindowId);
            this.windowId = plan.startupWindowId;
            this.shellWindowId = plan.startupWindowId;
            if (plan.setup) held = { entry: plan.setup, plan };
            else {
                await core.send(BeginReopeningPages({ reopens: true })).catch(() => undefined);
                await ShellBootHost.reopenLaunchWindows(shell, plan);
            }
        }
        if (this.role.opensCoreWindow)
            await QuitPreparation.cancelInterrupted(core, shell, this.windowId).catch(() => undefined);
        return held;
    }

    /** Brings back the other windows the last launch left open, behind this one, each under the identity the core saved it by. */
    public static async reopenLaunchWindows(shell: ShellTransport, plan: LaunchWindowPlan): Promise<void> {
        for (const id of plan.windowIds) {
            if (id !== plan.startupWindowId) await shell.reopenWindow(id);
        }
    }

    public async windowOpened(core: CrestCore, workspaceId: string): Promise<void> {
        if (this.savesWindow) await this.shell.browserReady();
        if (this.savesWindow) await this.presentLaunchChoice(core, workspaceId);
        // Private browsing opens on a Start Page, as the Mac's private window does.
        if (this.role.startsOnStartPage && !core.state.windows.get(this.windowId)?.shownTabs.some((tab) => tab.tabId))
            await this.showStartPage(core, workspaceId);
        // The tabs this window had loaded come back behind the one it shows.
        if (this.savesWindow) await core.send(ReopenTabs({ windowId: this.windowId })).catch(() => undefined);
    }

    /**
     * The launch's frontmost window opens as the person chose: on a Start Page,
     * which the core chooses or opens in the Space the window shows without
     * making it the tab the session remembers, or on the tab it left. Every other
     * window opens on the tab it left, as on the Mac, unless the core holds back
     * every page after launches that kept ending early.
     */
    private async presentLaunchChoice(core: CrestCore, workspaceId: string): Promise<void> {
        const plan = await core.query(
            LaunchPlan({
                workspaceId,
                platform: DevicePlatform.windows,
                environment: LaunchEnvironmentStatics.installed,
            }),
        );
        const chosen = this.launches && plan.startup === StartupBehavior.showStartPage;
        if (!plan.holdsBackEveryPage && !chosen) return;
        // Held back, a Start Page in a split would bring the pages beside it.
        await this.showStartPage(core, workspaceId, { outsideSplits: plan.holdsBackEveryPage });
    }

    public override startServices(core: CrestCore): void {
        const { shell, role } = this;
        // A standalone Quick Window can be the process's only browsing surface.
        if (role.isInWindowStack || this.quick?.windowId === null) FilterListUpdater.start(core, shell);
        // An installed Crest updates itself; the launch's window checks on schedule.
        if (role.isInWindowStack) void SoftwareUpdates.shared.start(shell, core, this.launches, this.build);
    }

    // #endregion

    // #region Actions - Closing

    public override sessionMade(session: Session): void {
        this.role.hearClose(new WindowClosing(session, this.shell));
    }

    public override async failed(error: unknown): Promise<void> {
        const { shell, role } = this;
        if (this.hello.defersBrowser) await shell.showDeferredBrowser().catch(() => undefined);
        const recovering = error instanceof SessionStartupFailure;
        const retriesInPlace = recovering && role.workspaceKind.isPrivate;
        if (!role.isInWindowStack && !retriesInPlace) await this.closeTransientFrame();
        if (recovering) shell.onCloseRequested = () => void shell.close();
    }

    /** Ends a window outside the window stack that closes before its session is made. */
    private async closeTransientFrame(): Promise<void> {
        if (this.closing.current) return;
        this.closing.current = true;
        if (this.borrowedCore) {
            const core = await this.borrowedCore.catch(() => null);
            await WindowClosing.endBorrowedBrowsing(this.shell, core, this.shellWindowId);
            return;
        }
        await WindowClosing.endPrivateBrowsing(this.shell, this.privateCore, this.shellWindowId);
    }

    // #endregion
}

import { type AppConfiguration, type Change, EngineCapability, EngineKind } from "@crest/contracts";
import { type CoreTransport, CrestCore, DevSocketTransport, type EngineBindingHandler } from "@crest/core-client";

import { BootHost } from "../BootHost";
import { PracticeSession } from "../guide/PracticeSession.svelte";
import type { HeldLaunch } from "../Session";
import { WindowRole } from "../WindowRole";
import type { DevelopmentWorkspace } from "./DevelopmentWorkspace";

/**
 * A window outside Crest's Chromium, which reaches the core over the
 * development bridge its address names and starts afresh every time. Product
 * builds leave every one of these out.
 */
export abstract class BridgeBootHost extends BootHost {
    // #region Static Variables

    /** The flag on the interface's address that names the bridge. */
    private static readonly bridgeFlag = "bridge";

    /** The bridge a window reaches when its address names none. */
    private static readonly defaultBridge = "ws://127.0.0.1:8787/core";

    /** The flag on the interface's address of a window shown beside native Crest. */
    private static readonly compareFlag = "compare";

    /** What every engine outside Crest's Chromium does. */
    private static readonly requiredCapabilities: readonly EngineCapability[] = [
        EngineCapability.pages,
        EngineCapability.navigation,
        EngineCapability.workspaceProfiles,
        EngineCapability.profileDeletion,
        EngineCapability.contentBlocking,
    ];

    // #endregion

    // #region Variables

    public readonly shell = null;
    public readonly savesWindow = false;
    public readonly restoresSearchCatalog = true;

    /** The flags of the interface's address. */
    protected readonly address: URLSearchParams;

    protected readonly bridge: DevSocketTransport;
    private readonly workspace: DevelopmentWorkspace;

    // #endregion

    // #region Constructors

    protected constructor(address: URLSearchParams, workspace: DevelopmentWorkspace) {
        super(WindowRole.browser, crypto.randomUUID());
        this.address = address;
        this.bridge = new DevSocketTransport(address.get(BridgeBootHost.bridgeFlag) ?? BridgeBootHost.defaultBridge);
        this.workspace = workspace;
    }

    // #endregion

    // #region Actions - Starting

    /** Starts the core over `transport` with `binding` as its engine, which does what `offered` adds to every engine's part. */
    protected async startBridgedCore(
        configuration: AppConfiguration,
        transport: CoreTransport,
        binding: EngineBindingHandler,
        offered: readonly EngineCapability[],
    ): Promise<CrestCore> {
        const core = await CrestCore.start(transport, configuration);
        await core.registerEngine(
            {
                kind: EngineKind.chromium,
                capabilities: [...offered, ...BridgeBootHost.requiredCapabilities],
                isDefault: true,
            },
            binding,
        );
        return core;
    }

    public openWorkspace(core: CrestCore): Promise<readonly Change[]> {
        return this.workspace.open(core);
    }

    /**
     * A window asked to start in first-run Setup is held for it as the
     * launch's window is, under the identity the core gives that window.
     */
    public async claimLaunch(core: CrestCore): Promise<HeldLaunch | null> {
        const held = await this.workspace.heldLaunch(core);
        if (held) this.windowId = held.plan.startupWindowId;
        return held;
    }

    /** A window shown beside native Crest opens on a Start Page over the practice's tabs. */
    public async windowOpened(core: CrestCore, workspaceId: string): Promise<void> {
        if (!this.address.has(BridgeBootHost.compareFlag)) return;
        const practice = core.state.workspaces.get(workspaceId);
        const first = practice?.order[0];
        if (first) PracticeSession.registerTabs(practice?.spaces.get(first));
        await this.showStartPage(core, workspaceId);
    }

    // #endregion
}

import type { AppConfiguration } from "@crest/contracts";
import type { CrestCore } from "@crest/core-client";

import { BridgeBootHost } from "../dev-engine/BridgeBootHost";
import { DevelopmentWorkspace } from "../dev-engine/DevelopmentWorkspace";
import { ComparisonGuests } from "./ComparisonGuests";

/** A window in the isolated Mac comparison host, which gives each page a Chromium guest of its own. */
export class ComparisonBootHost extends BridgeBootHost {
    // #region Static Variables

    /** The address the comparison host serves the interface at. */
    private static readonly origin = "chrome://crest-comparison";

    /** Whether the comparison host shows this document. */
    public static get isHere(): boolean {
        return `${location.protocol}//${location.host}` === ComparisonBootHost.origin;
    }

    // #endregion

    // #region Variables

    private readonly pages: ComparisonGuests;

    public override get guests(): ComparisonGuests {
        return this.pages;
    }

    // #endregion

    // #region Constructors

    public constructor() {
        super(new URLSearchParams(location.search), DevelopmentWorkspace.practice);
        this.pages = new ComparisonGuests();
    }

    // #endregion

    // #region Actions - Starting

    public startCore(configuration: AppConfiguration): Promise<CrestCore> {
        return this.startBridgedCore(configuration, this.bridge, this.pages, []);
    }

    /** Tells the local launcher that the window finished opening. */
    public override readyToPresent(): void {
        this.bridge.comparisonReady();
    }

    // #endregion
}

import type { AppConfiguration } from "@crest/contracts";
import type { CrestCore } from "@crest/core-client";

import { AnswerDelay } from "./AnswerDelay";
import { BridgeBootHost } from "./BridgeBootHost";
import { DevelopmentWorkspace } from "./DevelopmentWorkspace";
import { DevEngine } from "./DevEngine";

/**
 * A window in an ordinary browser, whose frames stand in for an engine. The
 * flags of its address choose its workspace and the delay that holds back
 * what the core sends.
 */
export class DevelopmentBootHost extends BridgeBootHost {
    // #region Variables

    private readonly frames: DevEngine;

    public override get engine(): DevEngine {
        return this.frames;
    }

    // #endregion

    // #region Constructors

    public constructor() {
        const address = new URLSearchParams(location.search);
        super(address, DevelopmentWorkspace.chosenBy(address));
        this.frames = new DevEngine();
    }

    // #endregion

    // #region Actions - Starting

    /** The development engine answers what the interface asks its pages directly. */
    public startCore(configuration: AppConfiguration): Promise<CrestCore> {
        const transport = this.frames.carrying(this.bridge, AnswerDelay.chosenBy(this.address));
        return this.startBridgedCore(configuration, transport, this.frames, this.frames.capabilities);
    }

    // #endregion
}

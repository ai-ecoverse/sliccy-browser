import type { AppConfiguration, Rejection } from "@crest/contracts";
import { CoreRejection, type ShellTransport } from "@crest/core-client";

import type { StorageRefusal } from "./StorageRefusal";
import { StorageRefusalReader } from "./StorageRefusalReader";

/**
 * A launch whose core couldn't open its session file, as the Mac's
 * `BrowserSessionStartupFailure`: the shell that hosts the core, the
 * configuration that names the session's folder, whether a newer Crest wrote
 * the file, which a restore must not undo, and the free disk space, in bytes,
 * the launch waits for, which leaves nothing to restore.
 */
export class SessionStartupFailure extends Error {
    // #region Static Variables

    private static readonly refusals = new StorageRefusalReader();

    // #endregion

    // #region Variables

    public readonly shell: ShellTransport;
    public readonly configuration: AppConfiguration;
    public readonly requiresNewerApp: boolean;
    public readonly neededSpace: bigint | null;

    // #endregion

    // #region Constructors

    private constructor(
        shell: ShellTransport,
        configuration: AppConfiguration,
        rejection: Rejection,
        refusal: StorageRefusal,
    ) {
        super(rejection.$kind);
        this.shell = shell;
        this.configuration = configuration;
        this.requiresNewerApp = refusal.requiresNewerApp;
        this.neededSpace = refusal.neededSpace;
    }

    // #endregion

    // #region Actions - Recognizing

    /** The failure `error` describes, when it is the core's refusal to open its session; otherwise `error` itself. */
    public static of(error: unknown, shell: ShellTransport, configuration: AppConfiguration): unknown {
        if (!(error instanceof CoreRejection)) return error;
        const refusal = SessionStartupFailure.refusals.respond(error.rejection);
        return refusal ? new SessionStartupFailure(shell, configuration, error.rejection, refusal) : error;
    }

    // #endregion
}

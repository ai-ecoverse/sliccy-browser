import { MenuLabel, messageOfRejection, RestoreClearedTabs, SetupLabel } from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import type { Session } from "../Session";
import { WindowNotices } from "../WindowNotices";
import { ClearedTabsGoneRejection } from "./ClearedTabsGoneRejection";

// #region Types

/** Tabs cleared or archived together, while the window's notice can still take that back once. */
interface OfferedClear {
    readonly spaceId: string;
    readonly clearId: string;
    readonly noticeKey: string;
    takenBack: boolean;
    restoring: boolean;
}

// #endregion

/**
 * Offers to take back open tabs cleared or archived together once from the
 * window's notice, as the Mac's `BrowserRootModel+ClearUndo` does: restoring
 * opens the tabs again through the core and dismisses the notice; a refusal
 * reports why.
 */
export class ClearUndo {
    // #region Static Variables

    private static readonly clearedTabsGone = new ClearedTabsGoneRejection();
    private static readonly noticeSymbol = "archivebox";

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly notices: WindowNotices;

    // #endregion

    // #region Constructors

    /** Creates the clear-undo offerer for the window open over `session`. */
    public constructor(session: Session, notices: WindowNotices = WindowNotices.shared) {
        this.session = session;
        this.notices = notices;
    }

    // #endregion

    // #region Actions - Undo

    /** Posts a notice that says the core's `message` and offers to restore `clearId` in `spaceId` once. */
    public offer(spaceId: string, clearId: string, message: string): void {
        const offered: OfferedClear = {
            spaceId,
            clearId,
            noticeKey: `clear-undo-${clearId}`,
            takenBack: false,
            restoring: false,
        };
        this.notices.post({
            message,
            symbol: ClearUndo.noticeSymbol,
            key: offered.noticeKey,
            action: {
                title: MenuLabel.undo.text,
                perform: () => void this.takeBack(offered),
            },
        });
    }

    private async takeBack(offered: OfferedClear): Promise<void> {
        if (offered.takenBack || offered.restoring) return;
        offered.restoring = true;
        const { core, workspaceId, windowId } = this.session;
        try {
            await core.send(
                RestoreClearedTabs({
                    workspaceId,
                    windowId,
                    spaceId: offered.spaceId,
                    clearId: offered.clearId,
                }),
            );
        } catch (error: unknown) {
            const rejection = error instanceof CoreRejection ? error.rejection : null;
            if (rejection && ClearUndo.clearedTabsGone.respond(rejection)) offered.takenBack = true;
            const message = rejection ? messageOfRejection(rejection) : null;
            this.notices.postFailure(message ?? SetupLabel.unexplained.text);
            return;
        } finally {
            offered.restoring = false;
        }
        offered.takenBack = true;
        this.notices.dismiss(offered.noticeKey);
    }

    // #endregion
}

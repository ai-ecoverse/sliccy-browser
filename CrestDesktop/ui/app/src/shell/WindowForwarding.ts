import { ChangeResponder, type WindowBroughtForward } from "@crest/contracts";

import type { Session } from "../Session";

/**
 * Brings the window in front when the core says so: for the tab a person
 * returned to from Picture in Picture, or the question a page asks before a
 * window or Crest closes. A minimized window comes back.
 */
export class WindowForwarding extends ChangeResponder {
    // #region Variables

    private readonly session: Session;

    // #endregion

    // #region Constructors

    private constructor(session: Session) {
        super();
        this.session = session;
    }

    // #endregion

    // #region Actions - Following

    /** Follows the core for the window open over `session`, until the answer is called. */
    public static follow(session: Session): () => void {
        const forwarding = new WindowForwarding(session);
        return session.core.state.subscribe((changes) => {
            for (const change of changes) forwarding.respond(change);
        });
    }

    public override windowBroughtForward(change: WindowBroughtForward): void {
        const { shell, shellWindowId } = this.session;
        if (change.windowId !== shellWindowId || !shell || shell.frame.active) return;
        void shell.focusWindow().catch(() => false);
    }

    // #endregion
}

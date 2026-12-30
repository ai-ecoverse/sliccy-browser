import {
    ChangeResponder,
    type CloseReady,
    messageOfRejection,
    PrepareToClosePages,
    PrepareToCloseWindows,
} from "@crest/contracts";
import { CoreRejection, CoreStatus } from "@crest/core-client";

import type { Session } from "../Session";
import { WindowNotices } from "../WindowNotices";

/**
 * A window the person closes, whose pages may ask before they go, as the
 * Mac's `BrowserWindowCloseGate`: the core asks each page that would go with
 * the window, in its own window, and the window closes once every page agreed,
 * or stays open.
 */
export class WindowCloseGate extends ChangeResponder {
    // #region Static Variables

    /** How often a held close is held again while a page asks; the shell gives each hold a minute. */
    private static readonly holdInterval = 20_000;

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly requestId = crypto.randomUUID();

    /** Whether every page agreed, once the core has answered; null until then. */
    private allowed: boolean | null = null;

    // #endregion

    // #region Constructors

    private constructor(session: Session) {
        super();
        this.session = session;
    }

    // #endregion

    // #region Actions - Asking

    /** Whether the browsing window open over `session` may go with every page that goes with it. */
    public static windowMayClose(session: Session): Promise<boolean> {
        const gate = new WindowCloseGate(session);
        const { requestId } = gate;
        return gate.ask(PrepareToCloseWindows({ requestId, windowIds: [session.windowId] }));
    }

    /** Whether the page a Quick Window shows may go. */
    public static pageMayClose(session: Session, pageId: string): Promise<boolean> {
        const gate = new WindowCloseGate(session);
        const { requestId } = gate;
        return gate.ask(PrepareToClosePages({ requestId, pageIds: [pageId] }));
    }

    /** Holds the native close until the core answers, and keeps the window open unless it may go. */
    private async ask(
        closing: ReturnType<typeof PrepareToCloseWindows | typeof PrepareToClosePages>,
    ): Promise<boolean> {
        const { core, shell } = this.session;
        if (!shell) return true;
        const hold = async (): Promise<boolean> =>
            (await shell.holdClose().catch(() => null))?.status === CoreStatus.ok;
        // A close that can't be held goes on by itself, so nothing can be asked.
        if (!(await hold())) return true;
        const holding = setInterval(() => void hold(), WindowCloseGate.holdInterval);
        // The answer can come with the intent's own changes, so the window listens before it asks.
        let stop = (): void => undefined;
        const answer = new Promise<boolean>((resolve) => {
            stop = core.state.subscribe((changes) => {
                for (const change of changes) this.respond(change);
                if (this.allowed !== null) resolve(this.allowed);
            });
        });
        let mayClose = false;
        try {
            await core.send(closing);
            mayClose = await answer;
        } catch (error) {
            // Another close still asks its pages; a core that can't answer leaves the window free to go.
            mayClose = !(error instanceof CoreRejection);
            const reason = error instanceof CoreRejection ? messageOfRejection(error.rejection) : null;
            if (reason) WindowNotices.shared.postFailure(reason);
        } finally {
            stop();
            clearInterval(holding);
            if (!mayClose) await shell.cancelClose().catch(() => undefined);
        }
        return mayClose;
    }

    // #endregion

    // #region Actions - Answers

    public override closeReady(change: CloseReady): void {
        if (change.requestId === this.requestId) this.allowed = change.allowed;
    }

    // #endregion
}

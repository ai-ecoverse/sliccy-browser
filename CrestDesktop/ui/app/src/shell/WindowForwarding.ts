import { ChangeResponder, type WindowBroughtForward } from "@crest/contracts";

import type { Session } from "../Session";

// #region Types

/** What a Crest window tells the others when it gains or loses the front. */
interface FrontReport {
    readonly windowId: string;
    readonly active: boolean;
}

// #endregion

/**
 * Brings the window in front when the core says so: for the tab a person
 * returned to from Picture in Picture, or the question a page asks before a
 * window or Crest closes. A minimized window comes back. The window it came
 * past may still take the front back by itself, as one whose page was just
 * answered does once that page has the keyboard again: this one then returns.
 * It never returns past another program, since only Crest's windows report
 * that they took the front.
 */
export class WindowForwarding extends ChangeResponder {
    // #region Static Variables

    /** How long, in milliseconds, after coming forward a lost front was taken by a window rather than a person. */
    private static readonly heldFor = 500;

    /**
     * How long, in milliseconds, the window that took the front gets to give its page the keyboard, which would bring
     * it forward once more.
     */
    private static readonly settlesAfter = 50;

    /** The channel Crest's windows report the front on. */
    private static readonly channelName = "crest-window-front";

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly channel: BroadcastChannel;

    /** The other Crest window in front, or null while this one or another program is. */
    private otherInFront: string | null = null;
    private wasActive = false;

    /** Until when, on the clock of `performance.now()`, the window returns to a front it loses. */
    private heldUntil = Number.NEGATIVE_INFINITY;

    /** Whether the window came forward and then lost the front. */
    private lostFront = false;
    private returning: ReturnType<typeof setTimeout> | undefined;

    // #endregion

    // #region Constructors

    private constructor(session: Session, channel: BroadcastChannel) {
        super();
        this.session = session;
        this.channel = channel;
    }

    // #endregion

    // #region Actions - Following

    /**
     * Follows the core for the window open over `session`, until the answer is called. The window reports on `channel`
     * when it gains or loses the front.
     */
    public static follow(session: Session, channel = new BroadcastChannel(WindowForwarding.channelName)): () => void {
        const forwarding = new WindowForwarding(session, channel);
        const stop = session.core.state.subscribe((changes) => {
            for (const change of changes) forwarding.respond(change);
        });
        const stopFront = forwarding.followFront();
        return () => {
            stop();
            stopFront();
        };
    }

    public override windowBroughtForward(change: WindowBroughtForward): void {
        const { shell, shellWindowId } = this.session;
        if (change.windowId !== shellWindowId || !shell || shell.frame.active) return;
        this.heldUntil = performance.now() + WindowForwarding.heldFor;
        this.lostFront = false;
        this.comeForward();
    }

    private comeForward(): void {
        void this.session.shell?.focusWindow().catch(() => false);
    }

    // #endregion

    // #region Actions - Front

    /** Reports this window's front to Crest's other windows, and hears theirs. */
    private followFront(): () => void {
        this.channel.onmessage = ({ data }: MessageEvent<FrontReport>) => {
            if (data.active || this.otherInFront === data.windowId)
                this.otherInFront = data.active ? data.windowId : null;
            this.returnToFront();
        };
        const stop = this.session.shell?.subscribeFrame(() => this.frontChanged());
        this.frontChanged();
        return () => {
            stop?.();
            clearTimeout(this.returning);
            if (this.wasActive) this.report(false);
            this.channel.close();
        };
    }

    private frontChanged(): void {
        const active = this.session.shell?.frame.active ?? false;
        if (active === this.wasActive) return;
        this.wasActive = active;
        this.lostFront = !active;
        this.report(active);
        this.returnToFront();
    }

    private report(active: boolean): void {
        this.channel.postMessage({ windowId: this.session.shellWindowId, active } satisfies FrontReport);
    }

    /** Returns past the Crest window that took the front, until a person could have chosen it. */
    private returnToFront(): void {
        clearTimeout(this.returning);
        if (!this.lostFront || this.otherInFront === null || performance.now() >= this.heldUntil) return;
        this.returning = setTimeout(() => this.comeForward(), WindowForwarding.settlesAfter);
    }

    // #endregion
}

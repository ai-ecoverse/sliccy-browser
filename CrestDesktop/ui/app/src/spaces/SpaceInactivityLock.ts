import { LockAllSpaces } from "@crest/contracts";
import type { CrestCore, ShellTransport } from "@crest/core-client";

/** Locks protected Spaces when this app gives up the foreground, as the Mac's scene does. */
export class SpaceInactivityLock {
    // #region Static Variables

    /** How long a different Crest window has to report that it took the foreground. */
    private static readonly handOver = 300;

    /** How long a window that is still opening has to report that it took the foreground. */
    private static readonly opening = 5_000;

    /** When this window last asked for another, which takes the foreground before it can report it. */
    private static askedForWindow = Number.NEGATIVE_INFINITY;

    // #endregion

    // #region Variables

    private readonly core: CrestCore;
    private readonly shell: ShellTransport;
    private readonly channel: BroadcastChannel;
    private lastActive = performance.timeOrigin + performance.now();
    private wasActive: boolean;
    private timer = 0;

    // #endregion

    // #region Constructors

    /** Starts with the shell's current activity and the channel shared by Crest windows. */
    public constructor(core: CrestCore, shell: ShellTransport, channel: BroadcastChannel) {
        this.core = core;
        this.shell = shell;
        this.channel = channel;
        this.wasActive = shell.frame.active;
    }

    // #endregion

    // #region Actions - Activity

    /** Follows shell activity and returns the cleanup for this window. */
    public listen(): () => void {
        this.channel.onmessage = (event: MessageEvent<{ readonly active: boolean; readonly at: number }>) => {
            if (!event.data.active) return;
            this.lastActive = Math.max(this.lastActive, event.data.at);
            SpaceInactivityLock.stopExpectingWindow();
        };
        const stop = this.shell.subscribeFrame(() => this.changed());
        if (this.wasActive) this.report(this.lastActive);
        return () => {
            stop();
            clearTimeout(this.timer);
            this.channel.close();
        };
    }

    private changed(): void {
        const active = this.shell.frame.active;
        if (active === this.wasActive) return;
        this.wasActive = active;
        const at = performance.timeOrigin + performance.now();
        if (active) {
            this.lastActive = at;
            clearTimeout(this.timer);
            this.report(at);
            return;
        }
        this.wait(at);
    }

    /** Tells Crest's other windows that this one took the foreground at `at`. */
    private report(at: number): void {
        this.channel.postMessage({ active: true, at });
    }

    /** Locks unless a Crest window reports that it took the foreground this one gave up at `at`. */
    private wait(at: number): void {
        clearTimeout(this.timer);
        this.timer = window.setTimeout(() => {
            if (this.shell.frame.active || this.lastActive > at) return;
            if (performance.now() - SpaceInactivityLock.askedForWindow < SpaceInactivityLock.opening) {
                this.wait(at);
                return;
            }
            void this.core.send(LockAllSpaces({ sceneWentInactive: true })).catch(() => undefined);
        }, SpaceInactivityLock.handOver);
    }

    /** A window this one opens takes the foreground, and Crest keeps it. */
    public static expectWindow(): void {
        SpaceInactivityLock.askedForWindow = performance.now();
    }

    /** The window this one asked for has come, or never will, so leaving Crest locks as soon as before. */
    public static stopExpectingWindow(): void {
        SpaceInactivityLock.askedForWindow = Number.NEGATIVE_INFINITY;
    }

    // #endregion
}

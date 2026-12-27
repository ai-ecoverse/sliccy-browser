/**
 * The newest value of each control a drag moves, handed on at most one an
 * animation frame and never while the last one is still on its way to the
 * core: a value that comes while one is out waits, and a newer one of the same
 * control's takes its place, so a slow core never builds a queue, values in
 * between are dropped, and each control's last one always arrives. The Mac's
 * color popover keeps the same pace for its well.
 */
export class PacedSend<T> {
    // #region Variables

    private readonly deliver: (value: T) => Promise<unknown>;
    /** Each control's value still to go, the one that has waited longest first. */
    private readonly waiting = new Map<object, T>();
    private frame: number | null = null;
    private sending = false;
    private idle = $state(true);

    /** Whether nothing waits and nothing is on its way, so what the core shows is the last value handed on. */
    public get isSettled(): boolean {
        return this.idle;
    }

    // #endregion

    // #region Constructors

    /** Hands each value on with `deliver`, whose promise settles once the core has taken it. */
    public constructor(deliver: (value: T) => Promise<unknown>) {
        this.deliver = deliver;
    }

    // #endregion

    // #region Actions - Sending

    /** Takes `value` as the newest of `control`'s, handed on at the next frame unless one is on its way. */
    public push(value: T, control: object): void {
        this.waiting.set(control, value);
        this.idle = false;
        if (this.frame === null && !this.sending) this.frame = requestAnimationFrame(() => this.send());
    }

    /** Hands on what waits now, as a drag ends, unless one is on its way, after which it follows. */
    public flush(): void {
        if (this.frame === null) return;
        cancelAnimationFrame(this.frame);
        this.send();
    }

    private send(): void {
        this.frame = null;
        const next = this.waiting.entries().next();
        if (next.done) {
            this.idle = !this.sending;
            return;
        }
        const [control, value] = next.value;
        this.waiting.delete(control);
        this.sending = true;
        void this.deliver(value)
            .catch(() => undefined)
            .finally(() => this.delivered());
    }

    private delivered(): void {
        this.sending = false;
        if (this.waiting.size > 0) {
            this.frame ??= requestAnimationFrame(() => this.send());
            return;
        }
        this.idle = this.frame === null;
    }

    // #endregion
}

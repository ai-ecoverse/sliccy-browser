import { motion as tokens, type SpringCurve, SpringMotion } from "@crest/design";

import { Timed } from "../animation/Timed";

/**
 * Glides the Space switcher's lane to where a mouse wheel's notches send it,
 * as the tab list does for the same notch. Another notch on the way moves the
 * goal on and keeps the speed.
 */
export class SpaceLaneGlide {
    // #region Static Variables

    /** How far the lane may stand from where the glide left it before something else has moved it, in pixels. */
    private static readonly tolerance = 1;

    // #endregion

    // #region Variables

    private readonly lane: HTMLElement;
    private readonly holds: () => boolean;
    private curve: SpringCurve | null = null;
    private request = 0;
    private began = 0;
    private from = 0;
    private goal = 0;
    private left = 0;

    /** Whether a swipe, a chosen Space or the keyboard has moved the lane since the last frame. */
    private get isInterrupted(): boolean {
        return this.holds() || Math.abs(this.lane.scrollLeft - this.left) > SpaceLaneGlide.tolerance;
    }

    // #endregion

    // #region Constructors

    /** Glides `lane`, unless `holds` says that it keeps still. */
    public constructor(lane: HTMLElement, holds: () => boolean) {
        this.lane = lane;
        this.holds = holds;
    }

    // #endregion

    // #region Actions - Gliding

    /** Sends the lane `distance` further than it already goes, up to its ends. */
    public turn(distance: number): void {
        const { lane } = this;
        const now = performance.now();
        const seconds = (now - this.began) / 1000;
        const isGliding = this.curve !== null && !this.isInterrupted;
        const velocity = isGliding ? (this.curve?.velocity(seconds) ?? 0) : 0;
        const start = isGliding ? this.goal : lane.scrollLeft;
        this.stop();
        this.goal = Math.min(lane.scrollWidth - lane.clientWidth, Math.max(0, start + distance));
        this.from = lane.scrollLeft;
        if (Timed.reducesMotion()) {
            lane.scrollLeft = this.goal;
            return;
        }
        this.curve = SpringMotion.travel(tokens.scrollAlignment, this.goal - this.from, velocity);
        this.began = now;
        this.left = this.from;
        this.request = requestAnimationFrame((time) => this.step(time));
    }

    /** Leaves the lane where it stands. */
    public stop(): void {
        cancelAnimationFrame(this.request);
        this.curve = null;
    }

    private step(now: number): void {
        const { curve, lane } = this;
        if (!curve) return;
        if (this.isInterrupted) {
            this.stop();
            return;
        }
        const elapsed = Math.max(0, now - this.began);
        const arrived = elapsed >= curve.duration;
        lane.scrollLeft = arrived ? this.goal : this.from + curve.position(elapsed / 1000);
        this.left = lane.scrollLeft;
        if (arrived) this.stop();
        else this.request = requestAnimationFrame((time) => this.step(time));
    }

    // #endregion
}

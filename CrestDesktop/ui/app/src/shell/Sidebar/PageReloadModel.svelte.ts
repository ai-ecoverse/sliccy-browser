import { Tween } from "svelte/motion";

import { entranceScale, motion } from "@crest/design";

import { MotionCurve } from "../../animation/MotionCurve";
import { Timed } from "../../animation/Timed";

/** The turn and Stop transition follow BrowserReloadFeedbackIcon on the Mac. */
export class PageReloadModel {
    // #region Static Variables

    // RotateCw starts with its tip 66 degrees clockwise from twelve o'clock.
    private static readonly fadeStart = 315 - 66 - 60;
    private static readonly remaining = 360 - PageReloadModel.fadeStart;
    // The arrow still turns this far while it fades into the X.
    private static readonly fadeArc = 75;

    // #endregion

    // #region Variables

    private readonly source: { readonly isLoading: boolean; reloadOrStop(): void };
    private readonly loading = $derived.by(() => this.source.isLoading);
    private readonly turn = new Tween(360);
    private readonly beforeFade = $derived(this.turn.current < PageReloadModel.fadeStart);
    private readonly stop = new Tween(0);
    private stopDegrees = 0;
    private wasVisible = false;
    private ready = $state(false);
    private followsTurn = $state(false);
    private lateTurn = $state(false);
    private readonly visible = $derived(this.ready && !this.beforeFade);

    // Rotate through the upper-left tip of the X during the fade.
    public readonly progress = $derived(
        this.followsTurn
            ? Math.min(
                  this.stop.current,
                  Math.max(0, (this.turn.current - PageReloadModel.fadeStart) / PageReloadModel.remaining),
              )
            : this.stop.current,
    );
    public readonly rotation = $derived(
        this.turn.current -
            (this.followsTurn ? (PageReloadModel.remaining - PageReloadModel.fadeArc) * this.progress : 0),
    );
    public readonly stopScale = new Tween(entranceScale);
    public readonly stopRotation = new Tween(0);
    public readonly stopOpacity = new Tween(0);

    // #endregion

    // #region Constructors

    public constructor(source: { readonly isLoading: boolean; reloadOrStop(): void }) {
        this.source = source;
        $effect(() => {
            if (!this.loading) {
                this.ready = false;
                return;
            }
            const timeout = setTimeout(() => {
                // Sample once. A late load must not pull the arrow backwards.
                this.followsTurn = this.beforeFade;
                this.lateTurn = !this.beforeFade && this.turn.current < 360;
                this.ready = true;
            }, motion.stopSymbolDelay);
            return () => clearTimeout(timeout);
        });
        $effect(() => {
            const reduced = Timed.reducesMotion();
            if (reduced) void this.turn.set(360, { duration: 0 });
            const late = this.ready && this.lateTurn;
            const timing = Timed.of(late ? motion.surface : motion.controlState);
            void this.stop.set(Number(this.ready), {
                duration: reduced || this.beforeFade ? 0 : timing.duration,
                easing: late ? MotionCurve.easeOut.bezier.easing : timing.easing,
            });
        });
        $effect(() => {
            const visible = this.visible;
            const reduced = Timed.reducesMotion();
            const fade = Timed.of(visible ? motion.surface : motion.controlState);
            const settle = Timed.of(visible ? motion.stopSettle : motion.controlState);
            const entering = visible && !this.wasVisible;
            this.wasVisible = visible;
            if (entering && !reduced) this.stopDegrees += 90;
            if (entering || reduced) {
                void this.stopRotation.set(this.stopDegrees, {
                    duration: reduced ? 0 : settle.duration,
                    // A late X picks up the moving arrow without easing in from rest.
                    easing: this.lateTurn ? MotionCurve.easeOut.bezier.easing : settle.easing,
                });
            }
            void this.stopOpacity.set(visible ? 1 : 0, {
                duration: reduced ? 0 : fade.duration,
                easing: fade.easing,
            });
            void this.stopScale.set(visible ? 1 : entranceScale, {
                duration: reduced ? 0 : settle.duration,
                easing: settle.easing,
            });
        });
    }

    // #endregion

    // #region Actions - Reload

    public activate(): void {
        if (!this.loading && !Timed.reducesMotion() && this.turn.current === 360 && this.stop.current === 0) {
            const timing = Timed.of(motion.reloadTurn);
            this.followsTurn = false;
            void this.turn.set(0, { duration: 0 });
            void this.turn.set(360, { duration: timing.duration, easing: timing.easing });
        }
        this.source.reloadOrStop();
    }

    // #endregion
}

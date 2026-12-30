import { DesignMotion, DesignTabPeekPose } from "@crest/contracts";
import { type Spring, type SpringCurve, SpringMotion } from "@crest/design";

import { Timed } from "../../animation/Timed";
import type { WindowAppearance } from "../../appearance/WindowAppearance.svelte";
import type { TabPeekArrangement, TabPeekPlace } from "./TabPeekArrangement";

// #region Types

/** The two icons on their way, from `origin` along `curve`. */
interface TabPeekFlight {
    readonly animations: readonly Animation[];
    readonly origin: number;
    /** Null once they stand where they were put at once. */
    readonly curve: SpringCurve | null;
}

// #endregion

/**
 * Carries the peeked site's icon over the tab's own, or back behind it, on the
 * spring that carries the Peek's card, as the Mac's `BrowserPlatformTabPeekStage`
 * does. One turned back sets off from where it stands, at the speed it moves.
 */
export class TabPeekMotion {
    // #region Static Variables

    private static readonly frameInterval = 1000 / 120;

    // #endregion

    // #region Variables

    private readonly appearance: WindowAppearance;
    private readonly own: HTMLElement;
    private readonly card: HTMLElement;
    private flight: TabPeekFlight | undefined;
    private target = 0;

    private get spring(): Spring {
        return {
            type: "spring",
            visualDuration: (this.appearance.current.peekOpenLength * DesignTabPeekPose.springFactor) / 1000,
            bounce: DesignMotion.peekTravel.bounce ?? 0,
        };
    }

    // #endregion

    // #region Constructors

    public constructor(appearance: WindowAppearance, own: HTMLElement, card: HTMLElement) {
        this.appearance = appearance;
        this.own = own;
        this.card = card;
    }

    // #endregion

    // #region Actions - Moving

    /** Stands both icons where `arrangement` rests them, without moving them there. */
    public rest(arrangement: TabPeekArrangement): void {
        this.fly(arrangement, 1, true);
    }

    /** Brings the peeked site's icon in front. */
    public open(arrangement: TabPeekArrangement): void {
        this.fly(arrangement, 1);
    }

    /** Turns the peeked site's icon back, and calls `gone` once it has gone. */
    public close(arrangement: TabPeekArrangement, gone: () => void): void {
        this.fly(arrangement, 0, false, gone);
    }

    /** Lets both icons stand as their styles place them. */
    public stop(): void {
        for (const animation of this.flight?.animations ?? []) animation.cancel();
        this.flight = undefined;
        this.target = 0;
    }

    private fly(arrangement: TabPeekArrangement, target: number, atOnce = false, landed?: () => void): void {
        const { origin, velocity } = this.current();
        this.stop();
        this.target = target;
        const spring = this.spring;
        const snaps = atOnce || spring.visualDuration === 0 || (origin === target && velocity === 0);
        const curve = snaps ? null : SpringMotion.travel(spring, target - origin, velocity);
        const duration = curve?.duration ?? 0;
        const count = Math.max(1, Math.ceil(duration / TabPeekMotion.frameInterval));
        const still = Timed.reducesMotion();
        const moments = Array.from({ length: count + 1 }, (_, index) =>
            arrangement.at(
                index === count || !curve ? target : origin + curve.position((index * duration) / count / 1000),
                still,
            ),
        );
        const timing: KeyframeAnimationOptions = { duration, fill: "both" };
        const animations = [
            this.own.animate(
                moments.map(({ own }) => TabPeekMotion.keyframe(own)),
                timing,
            ),
            this.card.animate(
                moments.map(({ card }) => TabPeekMotion.keyframe(card)),
                timing,
            ),
            // The order they stand in is not the compositor's to change, so it runs apart from what is.
            this.card.animate(
                moments.map(({ cardInFront }) => ({ zIndex: cardInFront ? 1 : -1 })),
                timing,
            ),
        ];
        const startTime = document.timeline.currentTime;
        for (const animation of animations) animation.startTime = startTime;
        this.flight = { animations, origin, curve };
        if (landed) animations[0].onfinish = landed;
    }

    /** How far the peeked site's icon has come, and how fast it moves, now. */
    private current(): { readonly origin: number; readonly velocity: number } {
        const flight = this.flight;
        if (!flight) return { origin: 0, velocity: 0 };
        const elapsed = Number(flight.animations[0].currentTime ?? 0);
        if (!flight.curve || elapsed >= flight.curve.duration) return { origin: this.target, velocity: 0 };
        const seconds = elapsed / 1000;
        return { origin: flight.origin + flight.curve.position(seconds), velocity: flight.curve.velocity(seconds) };
    }

    private static keyframe({ x, y, scale, angle, opacity }: TabPeekPlace): Keyframe {
        return { transform: `translate(${x * 100}%, ${y * 100}%) rotate(${angle}deg) scale(${scale})`, opacity };
    }

    // #endregion
}

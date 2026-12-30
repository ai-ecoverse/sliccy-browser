import { DesignTabPeekPose } from "@crest/contracts";

// #region Types

/** How one of the two icons stands at a moment, in shares of the icon's size and degrees. */
export interface TabPeekPlace {
    readonly scale: number;
    readonly x: number;
    readonly y: number;
    readonly opacity: number;
    readonly angle: number;
}

/** How the tab's own icon and the peeked site's stand together at a moment. */
export interface TabPeekMoment {
    readonly own: TabPeekPlace;
    readonly card: TabPeekPlace;
    readonly cardInFront: boolean;
}

// #endregion

/**
 * How a tab's own icon and the peeked site's stand together at rest, and the
 * way there, as the Mac's `BrowserTabPeekArrangement`, from the poses the core
 * gives every platform.
 */
export class TabPeekArrangement {
    // #region Static Variables

    /** Two cards of nearly one size, the peeked site's in front. */
    public static readonly cards = new TabPeekArrangement(DesignTabPeekPose.front, DesignTabPeekPose.back);

    /** The peeked site's icon in the place of the tab's own, where statuses replace icons. */
    public static readonly replacing = new TabPeekArrangement(
        DesignTabPeekPose.replacingFront,
        DesignTabPeekPose.replacingBack,
    );

    // #endregion

    // #region Variables

    public readonly front: TabPeekPlace;
    public readonly back: TabPeekPlace;

    // #endregion

    // #region Constructors

    private constructor(front: TabPeekPlace, back: TabPeekPlace) {
        this.front = front;
        this.back = back;
    }

    // #endregion

    // #region Actions - Posing

    /** How both icons stand `progress` of the way. With `still` each stands where it rests, and only fades. */
    public at(progress: number, still: boolean): TabPeekMoment {
        if (!still)
            return {
                own: this.backPlace(progress),
                card: this.frontPlace(progress),
                cardInFront: progress >= DesignTabPeekPose.crossing,
            };
        // The spring swings a little past either end, so nearly none is none.
        const moved = progress > DesignTabPeekPose.stillness ? 1 : 0;
        return {
            own: this.backPlace(moved),
            card: { ...this.front, opacity: TabPeekArrangement.share(progress) },
            cardInFront: true,
        };
    }

    /** The peeked site's icon: up out from behind the tab's own, then forward and down onto it. */
    private frontPlace(progress: number): TabPeekPlace {
        const { rise, crossing, hiddenScale, clearScale, fadeShare } = DesignTabPeekPose;
        const way = Math.max(0, progress);
        const lift = rise * Math.sin(Math.PI * Math.min(1, way));
        const scale =
            way < crossing
                ? hiddenScale + ((clearScale - hiddenScale) * way) / crossing
                : clearScale + ((this.front.scale - clearScale) * (way - crossing)) / (1 - crossing);
        return {
            scale,
            x: this.front.x * way,
            y: this.front.y * way - lift,
            opacity: Math.min(1, way / fadeShare),
            angle: 0,
        };
    }

    /** The tab's own icon: down and back. */
    private backPlace(progress: number): TabPeekPlace {
        return {
            scale: 1 + (this.back.scale - 1) * progress,
            x: this.back.x * progress,
            y: this.back.y * progress,
            opacity: 1 + (this.back.opacity - 1) * TabPeekArrangement.share(progress),
            angle: this.back.angle * progress,
        };
    }

    private static share(progress: number): number {
        return Math.min(1, Math.max(0, progress));
    }

    // #endregion
}

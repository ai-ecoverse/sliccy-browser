import type { Snippet } from "svelte";
import { innerHeight, innerWidth } from "svelte/reactivity/window";

import { DesignLayout, DesignSpacing } from "@crest/contracts";
import { entranceScale, motion } from "@crest/design";

import type { Presence } from "../animation/Presence";
import { Timed } from "../animation/Timed";
import type { PreviewPlace } from "./PreviewPlace";
import type { PreviewState } from "./PreviewState.svelte";

// #region Types

/** The preview and row geometry a card rests against. */
export interface PreviewSurfaceProps {
    readonly state: PreviewState;
    readonly place: PreviewPlace;
    readonly edge: number;
    readonly parent?: PreviewState;
    readonly children: Snippet;
}

// #endregion

/** Places a preview beside its row and grows it from that edge, as BrowserTabPreviewCardSlot does. */
export class PreviewSurfaceModel {
    // #region Static Variables

    private static readonly rise = 6;
    private static readonly estimatedHeight = 220;

    // #endregion

    // #region Variables

    private readonly slot: PreviewSurfaceProps;

    /** The preview element the pointer aims toward. */
    public element: HTMLDivElement | undefined;

    /** The measured height once the preview is laid out. */
    public height: number;

    /** The width of the card before applying its window cap. */
    public readonly preferredWidth = DesignLayout.tabPreviewWidth.points;

    /** The horizontal window coordinate of the preview's near edge. */
    public readonly left: number;

    /** The vertical window coordinate of the preview's top edge. */
    public readonly top: number;

    /** The point nearest the center of the row, in the preview's coordinates. */
    public readonly origin: string;

    private readonly width: number;

    /** The entrance pose and timing when the preview appears. */
    public get entrance(): Parameters<typeof Presence.transition>[1] {
        return {
            pose: { opacity: 0, scale: entranceScale },
            timing: Timed.reducesMotion() ? motion.hover : motion.tabPreview,
        };
    }

    /** The exit pose and timing when the preview goes away. */
    public get exit(): Parameters<typeof Presence.transition>[1] {
        return {
            pose: { opacity: 0 },
            timing: motion.hover,
            freezeTransform: true,
        };
    }

    // #endregion

    // #region Constructors

    /** Measures the preview and registers it as a target for the pointer. */
    public constructor(slot: PreviewSurfaceProps) {
        this.slot = slot;
        this.element = $state<HTMLDivElement>();
        this.height = $state(PreviewSurfaceModel.estimatedHeight);
        this.width = $derived(
            Math.min(this.preferredWidth, Math.max(0, (innerWidth.current ?? 0) - DesignSpacing.small.points * 2)),
        );
        const gap = DesignSpacing.small.points;
        this.left = $derived(
            Math.max(
                gap,
                Math.min(
                    this.slot.place.left(this.width, gap, this.slot.edge),
                    (innerWidth.current ?? 0) - this.width - gap,
                ),
            ),
        );
        this.top = $derived(
            Math.max(
                gap,
                Math.min(
                    this.slot.place.top(this.height, gap, PreviewSurfaceModel.rise),
                    (innerHeight.current ?? 0) - this.height - gap,
                ),
            ),
        );
        this.origin = $derived(this.slot.place.origin(this.left, this.top, this.width, this.height, gap));
        $effect(() => {
            const card = this.element;
            this.slot.state.card = card;
            return () => {
                if (this.slot.state.card === card) this.slot.state.card = undefined;
            };
        });
    }

    // #endregion

    // #region Actions - Pointer

    /** Keeps the card and its parent open while the pointer arrives. */
    public enter(): void {
        this.slot.parent?.enterCard();
        this.slot.state.enterCard();
    }

    /** Lets the card and its parent dismiss after the pointer leaves. */
    public leave(): void {
        this.slot.state.leaveCard();
        this.slot.parent?.leaveCard();
    }

    // #endregion
}

import { untrack } from "svelte";

import { CarryShape, DesignLayout, DesignMotion, type TabState } from "@crest/contracts";
import { motion } from "@crest/design";

import { SpringAnimation } from "../../animation/SpringAnimation";
import { Timed } from "../../animation/Timed";
import { SidebarLayout } from "../SidebarLayout";
import type { Lift, SidebarLift } from "./SidebarLift.svelte";

// #region Types

interface LiftPreviewSource {
    readonly drag: SidebarLift;
    readonly lift: Lift;
    readonly tab: TabState | undefined;
}

// #endregion

/** Keeps the grab point fixed as BrowserTabDragPreview changes shape. */
export class LiftPreviewModel {
    // #region Variables

    private readonly source: LiftPreviewSource;

    /** What the core says the tab becomes over what it aims at, or how it stood before the first answer. */
    private readonly shape = $derived.by(() => {
        const { lift, tab } = this.source;
        if (!tab) return CarryShape.Row;
        return lift.state?.shape ?? (tab.placement.isGrid ? CarryShape.Tile : CarryShape.Row);
    });
    public readonly card = $derived(this.shape === CarryShape.Card);
    public readonly tile = $derived(this.shape === CarryShape.Tile);
    public readonly favicon = $derived(this.shape === CarryShape.Favicon);
    /** What is said beside the preview: why the drop is refused, or what it makes of the tab it is over. */
    public readonly note = $derived.by(() => {
        const { state, refusal } = this.source.lift;
        return refusal ?? state?.tabDrop?.parts[state.tabDrop.lit]?.label.text;
    });
    /** What it may make with a tab whose row is too narrow to show it, which stands beside that row. */
    public readonly floated = $derived.by(() => {
        const { state, refusal } = this.source.lift;
        return state?.tabDrop?.floating && !refusal ? state.tabDrop : null;
    });
    private readonly size = $derived.by((): Pick<DOMRectReadOnly, "width" | "height"> => {
        const { lift, drag, tab } = this.source;
        const { sidebarLiftCardWidth, sidebarLiftCardHeight, sidebarLiftFaviconSize, sidebarLiftTileSize } =
            DesignLayout;
        const wasTile = tab?.placement.isGrid === true;
        if (this.card) return { width: sidebarLiftCardWidth, height: sidebarLiftCardHeight };
        if (this.favicon) return { width: sidebarLiftFaviconSize, height: sidebarLiftFaviconSize };
        if (!this.tile) return wasTile ? { width: lift.width, height: DesignLayout.sidebarRowHeight.points } : lift;
        if (lift.gap?.section.isGrid && drag.pinSize) return drag.pinSize;
        return wasTile ? lift : { width: sidebarLiftTileSize, height: sidebarLiftTileSize };
    });
    public readonly width = $derived(this.size.width);
    public readonly height = $derived(this.size.height);
    public readonly iconSize = $derived(this.card ? 32 : SidebarLayout.rowIconSize);
    public readonly pointer = $derived.by(() => `${this.source.lift.pointer.x}px ${this.source.lift.pointer.y}px`);

    // #endregion

    // #region Constructors

    public constructor(source: LiftPreviewSource) {
        this.source = source;
    }

    // #endregion

    // #region Actions - Presentation

    public attach(element: HTMLElement): void {
        const spring = new SpringAnimation(element);
        const { grab, width, height } = untrack(() => this.source.lift);
        let last = [width, height];
        const transform = ([drawnWidth, drawnHeight]: readonly number[], width: number, height: number): string =>
            `translate(${-grab.x * drawnWidth}px, ${-grab.y * drawnHeight}px) scale(${drawnWidth / width}, ${drawnHeight / height})`;
        $effect(() => {
            const { width, height } = this;
            const rise = Timed.reducesMotion() ? 1 : DesignMotion.sidebarLiftScale;
            const to = [width * rise, height * rise];
            const current = spring.sample();
            element.style.transform = transform(to, width, height);
            spring.play(
                motion.dragPreview,
                current?.pose ?? last,
                to,
                (pose) => ({ transform: transform(pose, width, height) }),
                current?.velocity,
            );
            last = to;
        });
        $effect(() => () => spring.cancel());
    }

    // #endregion
}

import { DesignLayout } from "@crest/contracts";

import type { SpacePager } from "./SpacePager";
import type { SpacePickerMetrics } from "./SpacePickerMetrics";

// #region Types

/** A picker frame in CSS pixels. */
export interface PickerFrame {
    readonly x: number;
    readonly y: number;
    readonly width: number;
    readonly height: number;
}

/** How far the lane fades at each end: as much as lies hidden past it, up to the whole fade. */
export interface PickerEdges {
    readonly previous: number;
    readonly next: number;
}

// #endregion

/** Places the picker segments within the scroll lane. */
export class SpacePickerTrack {
    // #region Variables

    /** The number of segments in the track. */
    public readonly count: number;

    /** Space before the track when it fits inside the lane. */
    public readonly offset: number;

    /** Measures a segment and the track's padding. */
    public readonly metrics: SpacePickerMetrics;

    private readonly pager: SpacePager;

    // #endregion

    // #region Constructors

    /** Centers the track in its lane while it fits. */
    public constructor(
        pager: SpacePager,
        metrics: SpacePickerMetrics,
        count: number,
        laneWidth: number,
        contentWidth: number,
    ) {
        this.pager = pager;
        this.metrics = metrics;
        this.count = count;
        this.offset = Math.max(0, (laneWidth - contentWidth) / 2);
    }

    // #endregion

    // #region Actions - Frames

    /** Places the segment with `index` relative to the track. */
    public segmentAt(index: number): PickerFrame {
        const { trackPadding, segmentWidth, segmentHeight } = this.metrics;
        return {
            x: trackPadding + index * segmentWidth,
            y: trackPadding,
            width: segmentWidth,
            height: segmentHeight,
        };
    }

    /** Places a fractional position relative to the scroll lane. */
    public frameAt(position: number): PickerFrame | null {
        const sample = this.pager.interpolate(position, this.count);
        if (!sample) return null;
        const frame = this.blend(this.segmentAt(sample.lower), this.segmentAt(sample.upper), sample.fraction);
        return { ...frame, x: frame.x + this.offset };
    }

    /** Interpolates between the frames of two segments or groups. */
    public blend(start: PickerFrame, end: PickerFrame, fraction: number): PickerFrame {
        return {
            x: start.x + (end.x - start.x) * fraction,
            y: start.y + (end.y - start.y) * fraction,
            width: start.width + (end.width - start.width) * fraction,
            height: start.height + (end.height - start.height) * fraction,
        };
    }

    // #endregion

    // #region Actions - Overflow

    /** Reads how far each end of the lane fades where it has scrolled to. */
    public overflowEdges(lane: HTMLElement): PickerEdges {
        const left = lane.scrollLeft;
        const hidden = lane.scrollWidth - lane.clientWidth - left;
        const fade = DesignLayout.spaceSwitcherFade.points;
        return { previous: Math.min(fade, Math.max(0, left)), next: Math.min(fade, Math.max(0, hidden)) };
    }

    // #endregion
}

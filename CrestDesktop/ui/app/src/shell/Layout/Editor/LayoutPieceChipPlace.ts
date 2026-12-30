import type { LayoutFrame, StandingPiece } from "@crest/contracts";

import { LayoutEditorMetrics } from "./LayoutEditorMetrics";

// #region Types

/** How large something draws, in pixels. */
interface ChipSize {
    readonly width: number;
    readonly height: number;
}

/** The parts of the window a chip keeps clear of: the bar its piece stands in, where it stands in one, and the editor's own controls. */
interface ChipSurroundings {
    readonly bar: LayoutFrame | null;
    readonly tray: LayoutFrame;
    readonly window: ChipSize;
}

// #endregion

/**
 * Where the picked piece's size chip stands, as the Mac's
 * `BrowserLayoutEditorCanvas.placeChip`: past the side of the piece that faces
 * the page, or under the piece down a rail and where that would cover the
 * editor's own text; below a piece in a bar along the window's top, and above
 * one along its bottom.
 */
export class LayoutPieceChipPlace {
    // #region Static Variables

    /** The room a chip keeps from the window's edges. */
    private static readonly margin = 4;

    // #endregion

    // #region Variables

    public readonly x: number;
    public readonly y: number;

    // #endregion

    // #region Constructors

    public constructor(stood: StandingPiece, chip: ChipSize, surroundings: ChipSurroundings) {
        const { bar, window } = surroundings;
        const place = bar
            ? LayoutPieceChipPlace.besideBar(stood.frame, chip, bar, window)
            : LayoutPieceChipPlace.besideSide(stood, chip, surroundings);
        const { margin } = LayoutPieceChipPlace;
        this.x = Math.min(Math.max(place.x, margin), window.width - chip.width - margin);
        this.y = Math.min(Math.max(place.y, margin), window.height - chip.height - margin);
    }

    // #endregion

    // #region Actions - Placing

    /** Past the bar's inner edge, clear of the grabber on it. */
    private static besideBar(
        frame: LayoutFrame,
        chip: ChipSize,
        bar: LayoutFrame,
        window: ChipSize,
    ): { x: number; y: number } {
        const { chipClearance, chipGap } = LayoutEditorMetrics;
        const isBelow = frame.y + frame.height / 2 < window.height / 2;
        const below = Math.max(frame.y + frame.height + chipGap, bar.y + bar.height + chipClearance);
        const above = Math.min(frame.y - chipGap, bar.y - chipClearance) - chip.height;
        return { x: frame.x + (frame.width - chip.width) / 2, y: isBelow ? below : above };
    }

    /** Past the side, clear of its width grip, or under the piece where that would cover the editor's controls. */
    private static besideSide(
        stood: StandingPiece,
        chip: ChipSize,
        { tray, window }: ChipSurroundings,
    ): { x: number; y: number } {
        const { chipClearance, chipGap, sideInset } = LayoutEditorMetrics;
        const { form, frame } = stood;
        const start = stood.reach.x - sideInset;
        const end = stood.reach.x + stood.reach.width + sideInset;
        const isLeft = frame.x + frame.width / 2 < window.width / 2;
        const past = {
            x: isLeft ? end + 2 * chipGap : start - 2 * chipGap - chip.width,
            y: frame.y + (frame.height - chip.height) / 2,
        };
        if (!form.isRail && !LayoutPieceChipPlace.covers(past, chip, tray)) return past;
        const below = frame.y + frame.height + chipClearance;
        const fits = below + chip.height <= window.height - LayoutPieceChipPlace.margin;
        const x = frame.x + (frame.width - chip.width) / 2;
        return {
            x: chip.width <= end - start ? Math.min(Math.max(x, start), end - chip.width) : x,
            y: fits ? below : frame.y - chipClearance - chip.height,
        };
    }

    private static covers(place: { x: number; y: number }, chip: ChipSize, other: LayoutFrame): boolean {
        return (
            place.x < other.x + other.width &&
            place.x + chip.width > other.x &&
            place.y < other.y + other.height &&
            place.y + chip.height > other.y
        );
    }

    // #endregion
}

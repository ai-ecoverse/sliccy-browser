import { type LayoutFrame, type LayoutPiece, LayoutShare, type StandingPiece } from "@crest/contracts";

import type { PointerPlace } from "../../../core/PointerDrag.svelte";
import type { LayoutPlace } from "./LayoutPlace";

// #region Types

/** A piece of the layout, and where the core stands it. */
interface PlacedPiece {
    readonly piece: LayoutPiece;
    readonly stood: StandingPiece;
}

// #endregion

/**
 * The line between two pieces that grow beside each other, across a row or
 * down one side on lines of their own, as the Mac's
 * `BrowserLayoutEditorShareLine`. A drag of it sets how they split the room
 * they share, snapping to quarters and thirds.
 */
export class LayoutShareLine {
    // #region Static Variables

    /** How far either side of it a press takes the line. */
    private static readonly reach = 5;

    /** How far two edges may stand apart and still meet. */
    private static readonly tolerance = 0.5;

    // #endregion

    // #region Variables

    /** The piece before the line and the one after it. */
    public readonly first: LayoutPiece;
    public readonly second: LayoutPiece;

    /** Whether they stand across a row, the line upright between them. */
    public readonly isAcross: boolean;

    private readonly before: LayoutFrame;
    private readonly after: LayoutFrame;

    /** How they split their room now, or evenly where their weights make none of the core's shares. */
    public get share(): LayoutShare {
        return LayoutShareLine.shareOf(this.first.weight, this.second.weight);
    }

    /** The part of their room each takes, the first's first. */
    public get text(): string {
        const { share } = this;
        return `${share.title} · ${LayoutShareLine.shareOf(share.otherWeight, share.weight).title}`;
    }

    /** Where a press takes the line: either side of its middle, along all of the room between the pieces. */
    public get hitFrame(): LayoutFrame {
        const { after, before, isAcross } = this;
        const { reach } = LayoutShareLine;
        if (isAcross) {
            const y = Math.max(before.y, after.y);
            const middle = (before.x + before.width + after.x) / 2;
            const height = Math.min(before.y + before.height, after.y + after.height) - y;
            return { x: middle - reach, y, width: 2 * reach, height };
        }
        const x = Math.max(before.x, after.x);
        const middle = (before.y + before.height + after.y) / 2;
        const width = Math.min(before.x + before.width, after.x + after.width) - x;
        return { x, y: middle - reach, width, height: 2 * reach };
    }

    // #endregion

    // #region Constructors

    private constructor(first: PlacedPiece, second: PlacedPiece, isAcross: boolean) {
        this.first = first.piece;
        this.second = second.piece;
        this.before = first.stood.frame;
        this.after = second.stood.frame;
        this.isAcross = isAcross;
    }

    // #endregion

    // #region Actions - Reading

    /**
     * The line between the two pieces that grow where the piece `id` stands,
     * it one of them: the only two across its row, side by side, or the only
     * two down its side, one above the other with nothing between.
     */
    public static beside(
        id: string,
        standing: readonly StandingPiece[],
        places: readonly LayoutPlace[],
    ): LayoutShareLine | null {
        const placed = standing.flatMap((stood) => {
            const piece = places.find((place) => place.piece.id === stood.id)?.piece;
            return piece ? [{ piece, stood }] : [];
        });
        const picked = placed.find(({ piece }) => piece.id === id);
        if (!picked?.piece.grows) return null;
        const { isAcross } = picked.stood.form;
        const along = isAcross
            ? placed.filter(({ stood }) => LayoutShareLine.sharesRow(stood, picked.stood))
            : placed.filter(({ stood }) => LayoutShareLine.sharesColumns(stood, picked.stood));
        const [first, second, ...others] = along
            .filter(({ piece }) => LayoutShareLine.grows(piece, isAcross))
            .toSorted((a, b) => LayoutShareLine.start(a.stood, isAcross) - LayoutShareLine.start(b.stood, isAcross));
        if (!first || !second || others.length > 0) return null;
        const from = LayoutShareLine.end(first.stood, isAcross) - LayoutShareLine.tolerance;
        const to = LayoutShareLine.start(second.stood, isAcross) + LayoutShareLine.tolerance;
        const isParted = along.some(
            ({ stood }) => LayoutShareLine.start(stood, isAcross) >= from && LayoutShareLine.end(stood, isAcross) <= to,
        );
        return from > to || isParted ? null : new LayoutShareLine(first, second, isAcross);
    }

    /** The share a drag of the line to `place` sets: the part of the two pieces' run that lies before it, snapped. */
    public shareAt(place: PointerPlace): LayoutShare {
        const { after, before, isAcross } = this;
        const start = isAcross ? before.x : before.y;
        const end = isAcross ? after.x + after.width : after.y + after.height;
        const fraction = ((isAcross ? place.x : place.y) - start) / Math.max(end - start, 1);
        return LayoutShare.all.reduce((near, share) =>
            Math.abs(share.fraction - fraction) < Math.abs(near.fraction - fraction) ? share : near,
        );
    }

    private static shareOf(weight: number, otherWeight: number): LayoutShare {
        return (
            LayoutShare.all.find((share) => share.weight === weight && share.otherWeight === otherWeight) ??
            LayoutShare.half
        );
    }

    /** Whether `piece` takes the room its run leaves, across a row or down a wide side. */
    private static grows(piece: LayoutPiece, isAcross: boolean): boolean {
        const { controlUnits, side } = piece.kind;
        return piece.grows && controlUnits === null && (isAcross || (side?.grows ?? false));
    }

    private static start({ frame }: StandingPiece, isAcross: boolean): number {
        return isAcross ? frame.x : frame.y;
    }

    private static end({ frame }: StandingPiece, isAcross: boolean): number {
        return isAcross ? frame.x + frame.width : frame.y + frame.height;
    }

    /** Whether two pieces stand in the same row, which gives both the same reach. */
    private static sharesRow(piece: StandingPiece, other: StandingPiece): boolean {
        const [a, b] = [piece.reach, other.reach];
        return piece.form.isAcross && a.x === b.x && a.y === b.y && a.width === b.width && a.height === b.height;
    }

    /** Whether two pieces stand down the same wide side, over any of the same width. */
    private static sharesColumns(piece: StandingPiece, other: StandingPiece): boolean {
        const [a, b] = [piece.frame, other.frame];
        const isDown = !piece.form.isAcross && !piece.form.isRail && !other.form.isRail;
        return isDown && a.x < b.x + b.width && b.x < a.x + a.width;
    }

    // #endregion
}

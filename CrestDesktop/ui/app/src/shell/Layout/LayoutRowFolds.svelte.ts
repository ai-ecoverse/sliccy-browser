import type { Attachment } from "svelte/attachments";
import { SvelteMap } from "svelte/reactivity";

import {
    DesignSpacing,
    LayoutForm,
    type LayoutMeasure,
    type LayoutPiece,
    type LayoutRow,
    type LayoutRowPlacement,
    PlaceRow,
} from "@crest/contracts";
import { glyphs } from "@crest/design";

import { FrameAnswer } from "../../core/FrameAnswer.svelte";
import { LayoutItems } from "./LayoutItems";
import type { LayoutPieces } from "./LayoutPieces.svelte";

// #region Types

/** The row whose pieces fold, and what they draw through. */
export interface LayoutRowSource {
    readonly row: LayoutRow;
    readonly pieces: LayoutPieces;
}

// #endregion

/**
 * What a row too narrow for its pieces folds into its More button, which the
 * core chooses as the Mac's `BrowserLayoutRowFit` asks it to, and the popover
 * that shows those pieces. The rest share the row's room by the style sheet.
 */
export class LayoutRowFolds {
    // #region Variables

    private readonly source: LayoutRowSource;
    private readonly answer: FrameAnswer<PlaceRow>;
    private asked: PlaceRow | null = null;

    /** How wide each piece last drew in the row, by its identity: nothing for one with nothing to show. */
    private readonly drawn = new SvelteMap<string, number>();

    /** How wide the row stands. */
    public width = $state(0);

    /** Where the More button stood as it was pressed, while its popover is open. */
    public anchor: DOMRect | null = $state.raw(null);

    /** The More button, whose press the open popover leaves to it. */
    public button: HTMLButtonElement | null = $state.raw(null);

    /** The row's pieces, in order. */
    private readonly all: readonly LayoutPiece[] = $derived.by(() => LayoutItems.pieces(this.source.row.items));

    private readonly foldedIds: ReadonlySet<string> = $derived.by(
        () => new Set(this.answer.current?.spots.flatMap((spot) => (spot.isFolded ? spot.componentId : []))),
    );

    /** The pieces that stand in the row. */
    public readonly shown: readonly LayoutPiece[] = $derived.by(() =>
        this.all.filter((piece) => !this.foldedIds.has(piece.id)),
    );

    /** The folded pieces the popover shows: those with something to do there. */
    public readonly folded: readonly LayoutPiece[] = $derived.by(() => {
        const offered = this.source.pieces.layout.described?.offeredInMore ?? [];
        return this.all.filter((piece) => this.foldedIds.has(piece.id) && offered.includes(piece.id));
    });

    // #endregion

    // #region Constructors

    public constructor(source: LayoutRowSource) {
        this.source = source;
        this.answer = new FrameAnswer(source.pieces.session, () => this.asked);
        $effect(() => this.follow(this.question()));
        $effect(() => () => this.answer.end());
    }

    // #endregion

    // #region Actions - Folding

    /** Asks what `next` folds, unless only the width moved, within what the last answer holds for. */
    private follow(next: PlaceRow | null): void {
        const placement = this.answer.current;
        if (!next || (placement && LayoutRowFolds.holds(placement, this.asked, next))) return;
        this.asked = next;
        this.answer.ask();
    }

    private question(): PlaceRow | null {
        const { row, pieces } = this.source;
        const { described, placement } = pieces.layout;
        if (this.width <= 0 || !described || !placement) return null;
        return PlaceRow({
            row,
            width: this.width,
            gap: DesignSpacing.small.points,
            folds: true,
            moreWidth: glyphs.toolbar.size,
            keptInView: described.keptInView,
            measures: this.all.map((piece) => this.measureOf(piece)),
            keepsInReach: false,
        });
    }

    /** How narrow `piece` may draw and how wide it stands, by the core's sizes, or as it draws where they leave it open. */
    private measureOf(piece: LayoutPiece): LayoutMeasure {
        const sizing = this.source.pieces.sizing(piece, LayoutForm.row);
        const drawn = this.drawn.get(piece.id);
        const isEmpty = drawn === 0 && !piece.kind.role.isEmptyRoom;
        if (isEmpty) return { componentId: piece.id, least: 0, full: 0, grows: false, whole: 0 };
        const natural = sizing?.growsAcross ? 0 : (drawn ?? 0);
        const full = sizing?.fixedWidth ?? natural;
        const least = sizing?.leastWidth ?? full;
        return {
            componentId: piece.id,
            least,
            full: Math.max(least, full),
            grows: sizing?.growsAcross ?? false,
            whole: 0,
        };
    }

    /** Reads how wide `piece` draws while it stands in the row. */
    public measuring(piece: LayoutPiece): Attachment<HTMLElement> {
        return (element) => {
            const observer = new ResizeObserver(() => this.drawn.set(piece.id, element.offsetWidth));
            observer.observe(element);
            return () => observer.disconnect();
        };
    }

    private static holds(placement: LayoutRowPlacement, asked: PlaceRow | null, next: PlaceRow): boolean {
        const { leastWidth, mostWidth } = placement.hold;
        return (
            asked?.row === next.row &&
            asked.keptInView === next.keptInView &&
            next.width > leastWidth &&
            next.width < mostWidth &&
            next.measures.every(({ least, full, grows }, index) => {
                const kept = asked.measures[index];
                return kept?.least === least && kept.full === full && kept.grows === grows;
            })
        );
    }

    // #endregion

    // #region Actions - Popover

    /** Opens the folded pieces under `button`, or closes them. */
    public toggle(button: HTMLButtonElement): void {
        this.button = button;
        this.anchor = this.anchor ? null : button.getBoundingClientRect();
    }

    public close(): void {
        this.anchor = null;
    }

    // #endregion
}

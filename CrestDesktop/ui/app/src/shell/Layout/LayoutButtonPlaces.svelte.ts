import { type BrowserCommand, type LayoutFrame, LayoutPieceKind, PlaceActions } from "@crest/contracts";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import type { CoreConnection } from "../../Session";
import type { LayoutPieceProps } from "./LayoutPieceProps";

// #region Types

/** The piece whose buttons are placed, as it draws now. */
interface LayoutButtonPlacesSource {
    readonly current: LayoutPieceProps;
}

/** One of a piece's buttons where it stands in the piece. */
export interface PlacedButton {
    readonly id: string;
    readonly command: BrowserCommand;
    readonly frame: LayoutFrame;
}

// #endregion

/** Where the core stands each button of a piece, those its run leaves out giving the rest their room. */
export class LayoutButtonPlaces {
    // #region Variables

    private readonly source: LayoutButtonPlacesSource;
    private readonly answer: CoreAnswer<PlaceActions>;

    /** The piece's buttons in order. Until the core answers they stand in a line, a cell each. */
    public readonly buttons: readonly PlacedButton[] = $derived.by(() => {
        const { piece, form, run } = this.source.current;
        const frames = new Map(this.answer.current?.places.map((place) => [place.cellId, place.frame]));
        const { unitPoints, gapPoints } = LayoutPieceKind;
        const cells = piece.actions?.cells.filter(({ id }) => !run?.leavesOut(id)) ?? [];
        const isPlaced = cells.every(({ id, command }) => !command || frames.has(id));
        return cells.flatMap(({ id, command }, index) => {
            if (!command) return [];
            const start = index * (unitPoints + gapPoints);
            const standing = { x: form.isRail ? 0 : start, y: form.isRail ? start : 0 };
            const frame = isPlaced ? frames.get(id) : { ...standing, width: unitPoints, height: unitPoints };
            return frame ? [{ id, command, frame }] : [];
        });
    });

    /** How wide the buttons reach. */
    public readonly width: number = $derived.by(() =>
        Math.max(0, ...this.buttons.map(({ frame }) => frame.x + frame.width)),
    );

    /** How tall the buttons reach. */
    public readonly height: number = $derived.by(() =>
        Math.max(0, ...this.buttons.map(({ frame }) => frame.y + frame.height)),
    );

    // #endregion

    // #region Constructors

    public constructor(session: CoreConnection, source: LayoutButtonPlacesSource) {
        this.source = source;
        this.answer = new CoreAnswer(session, () => this.question());
    }

    // #endregion

    // #region Actions - Placing

    private question(): PlaceActions | null {
        const { piece, form, pieces, run } = this.source.current;
        const facts = pieces.sized(piece, form)?.facts;
        if (!facts) return null;
        const own = new Set(piece.actions?.cells.map(({ id }) => id));
        return PlaceActions({
            piece,
            facts,
            hidden: run?.hidden.filter((id) => own.has(id)) ?? [],
            band: LayoutPieceKind.rowPoints,
        });
    }

    // #endregion
}

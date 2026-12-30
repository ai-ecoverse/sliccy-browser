import { type LayoutForm, SpaceSelectorShowsName, type SpaceState } from "@crest/contracts";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import type { LayoutPieces } from "./LayoutPieces.svelte";

// #region Types

/** The way a Space Selector stands, and the window it switches. */
export interface SpaceSelectorSource {
    readonly form: LayoutForm;
    readonly pieces: LayoutPieces;
}

// #endregion

/** The Space Selector: whether it has room for the shown Space's name, and the list of every Space it opens. */
export class SpaceSelectorModel {
    // #region Variables

    private readonly source: SpaceSelectorSource;
    private readonly named: CoreAnswer<SpaceSelectorShowsName>;

    /** How wide the control stands. */
    public width = $state(0);

    /** The control, whose press its open list leaves to it. */
    public button: HTMLButtonElement | null = $state.raw(null);

    /** Where the control stood as it was pressed, while its list is open. */
    public anchor: DOMRect | null = $state.raw(null);

    /** Whether the shown Space's name stands beside its crest. */
    public get showsName(): boolean {
        return this.named.current === true;
    }

    // #endregion

    // #region Constructors

    public constructor(source: SpaceSelectorSource) {
        this.source = source;
        this.named = new CoreAnswer(source.pieces.session, () =>
            this.width > 0 ? SpaceSelectorShowsName({ form: source.form, width: this.width }) : null,
        );
    }

    // #endregion

    // #region Actions - Listing

    /** Opens the list from the control, or puts it away. */
    public toggle(): void {
        this.anchor = this.anchor ? null : (this.button?.getBoundingClientRect() ?? null);
    }

    /** Puts the list away. */
    public close(): void {
        this.anchor = null;
    }

    /** Shows `space` and puts the list away. */
    public pick(space: SpaceState): void {
        this.close();
        this.source.pieces.selectSpace(space.id);
    }

    /** Whether `space` stands in under its primary Space. */
    public static isSubSpace(space: SpaceState): boolean {
        return !!space.membership?.primaryId;
    }

    // #endregion
}

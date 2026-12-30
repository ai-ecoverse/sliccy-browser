import { type LayoutForm, SpaceSelectorShowsName, type SpaceState } from "@crest/contracts";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import type { LayoutPieces } from "./LayoutPieces.svelte";
import { PieceFlyout } from "./PieceFlyout.svelte";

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

    /** The list of every Space. */
    public readonly flyout = new PieceFlyout();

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

    /** Shows `space` and puts the list away. */
    public pick(space: SpaceState): void {
        this.flyout.close();
        this.source.pieces.selectSpace(space.id);
    }

    /** Whether `space` stands in under its primary Space. */
    public static isSubSpace(space: SpaceState): boolean {
        return !!space.membership?.primaryId;
    }

    // #endregion
}

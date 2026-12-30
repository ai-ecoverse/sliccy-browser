import type { StandingPiece } from "@crest/contracts";

/** How many units a piece reaches along its run where it stands. */
export class LayoutPieceUnits {
    // #region Variables

    public readonly units: number;

    // #endregion

    // #region Constructors

    public constructor(stood: StandingPiece) {
        const { form, frame, resizing } = stood;
        const length = form.isAcross ? frame.width : frame.height;
        this.units = Math.max(1, Math.round((length - resizing.margin + resizing.gap) / resizing.pitch));
    }

    // #endregion
}

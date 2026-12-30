import { LayoutForm, type LayoutPiece } from "@crest/contracts";

import { LayoutComponentSamples } from "./LayoutComponentSamples.svelte";
import { LayoutEditorMetrics } from "./LayoutEditorMetrics";
import { LayoutFaceRoom } from "./LayoutFaceRoom";
import type { LayoutLift } from "./LayoutLift";

/**
 * How a carried piece draws under the pointer: a component whole, as a piece
 * of it starts down a sidebar, scaled to what a hand holds, and buttons as
 * they stood.
 */
export class LayoutCarriedPicture {
    // #region Variables

    public readonly piece: LayoutPiece;
    public readonly form: LayoutForm;
    public readonly room: LayoutFaceRoom;

    /** Its size before it is scaled, and by how much it is. */
    public readonly width: number;
    public readonly height: number;
    public readonly scale: number;

    // #endregion

    // #region Constructors

    public constructor(lift: LayoutLift, samples: LayoutComponentSamples) {
        const { piece, size } = lift;
        const { carriedHeight, carriedWidth } = LayoutEditorMetrics;
        const isSample = LayoutComponentSamples.standsDown(piece.kind);
        this.piece = piece;
        this.form = isSample ? LayoutForm.column : LayoutForm.row;
        this.width = isSample ? samples.width : size.width;
        this.height = isSample ? (samples.height(piece.kind) ?? size.height) : size.height;
        this.room = isSample ? samples.room(piece.kind) : LayoutFaceRoom.starting(size.width, 1, 1);
        this.scale = Math.min(1, carriedWidth / this.width, carriedHeight / this.height);
    }

    // #endregion
}

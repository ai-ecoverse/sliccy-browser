import type { Attachment } from "svelte/attachments";

import type { LayoutForm, LayoutPiece } from "@crest/contracts";

import type { LayoutButtonRun } from "./LayoutButtonRun.svelte";
import type { LayoutPieces } from "./LayoutPieces.svelte";

/** What each piece's component is given: the piece, the way it stands, and the window's parts. */
export interface LayoutPieceProps {
    readonly piece: LayoutPiece;
    readonly form: LayoutForm;
    readonly pieces: LayoutPieces;
    /** Which of the piece's buttons its row leaves out while they can't run. */
    readonly run?: LayoutButtonRun;
    /** Reads how wide the piece draws, for the row that places it. */
    readonly measure?: Attachment<HTMLElement>;
}

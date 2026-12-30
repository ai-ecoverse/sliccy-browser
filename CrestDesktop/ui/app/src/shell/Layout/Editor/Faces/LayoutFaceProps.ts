import type { LayoutForm, LayoutPiece } from "@crest/contracts";

import type { LayoutFaceContents } from "../LayoutFaceContents.svelte";
import type { LayoutFaceRoom } from "../LayoutFaceRoom";

/** What every picture of a piece in the layout editor is given: the piece, how it stands and in what room, and what the window has to show in it. */
export interface LayoutFaceProps {
    readonly piece: LayoutPiece;
    readonly form: LayoutForm;
    readonly room: LayoutFaceRoom;
    readonly contents: LayoutFaceContents;
}

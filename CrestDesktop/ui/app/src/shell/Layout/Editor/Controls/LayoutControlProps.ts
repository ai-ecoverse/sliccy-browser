import type { LayoutPiece, LayoutPieceControl, LayoutPieceSetting } from "@crest/contracts";

import type { LayoutEditorSession } from "../LayoutEditorSession.svelte";

/** What every setting of a piece is drawn with: its words, its control as the core answers it, and the piece it sets. */
export interface LayoutControlProps<Control extends LayoutPieceControl = LayoutPieceControl> {
    readonly setting: LayoutPieceSetting;
    readonly control: Control;
    readonly piece: LayoutPiece;
    readonly editor: LayoutEditorSession;
}

import type { BrowserCommand } from "@crest/contracts";

import type { LayoutPieces } from "./LayoutPieces.svelte";

/** What each button of a layout is given: the command it runs, and the window's parts. */
export interface LayoutButtonProps {
    readonly command: BrowserCommand;
    readonly pieces: LayoutPieces;
}

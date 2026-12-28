import type { Snippet } from "svelte";

import { type LayoutPiece, type LayoutPieceRoleVisitor, visitLayoutPieceRole } from "@crest/contracts";

// #region Types

/** What a Space's page draws for each of the Space's own pieces. */
interface SidebarSpaceDrawings {
    readonly pins: Snippet;
    readonly extensions: Snippet;
    readonly tabs: Snippet;
}

// #endregion

/** Names what a Space's page draws for a piece the window's layout stands in it, as the Mac's `BrowserLayoutSpaceParts`. */
export class SidebarSpaceParts implements LayoutPieceRoleVisitor<Snippet | null> {
    // #region Variables

    private readonly drawings: SidebarSpaceDrawings;

    // #endregion

    // #region Constructors

    private constructor(drawings: SidebarSpaceDrawings) {
        this.drawings = drawings;
    }

    // #endregion

    // #region Actions - Drawing

    /** What of `drawings` stands for `piece`, or null for a piece that isn't the Space's own. */
    public static of(piece: LayoutPiece, drawings: SidebarSpaceDrawings): Snippet | null {
        return visitLayoutPieceRole(piece.kind.role, new SidebarSpaceParts(drawings));
    }

    public windowControls(): null {
        return null;
    }

    public command(): null {
        return null;
    }

    public addressField(): null {
        return null;
    }

    public pinnedTiles(): Snippet {
        return this.drawings.pins;
    }

    public pinnedCells(): Snippet {
        return this.drawings.extensions;
    }

    public tabList(): Snippet {
        return this.drawings.tabs;
    }

    public spaceSwitcher(): null {
        return null;
    }

    public spaceSelector(): null {
        return null;
    }

    public widgetDeck(): null {
        return null;
    }

    public emptyRoom(): null {
        return null;
    }

    // #endregion
}

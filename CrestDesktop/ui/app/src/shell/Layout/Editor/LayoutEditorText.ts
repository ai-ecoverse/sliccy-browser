import type { LayoutCorner, LayoutCornerOwner, LayoutPiece } from "@crest/contracts";

/** The layout editor's own words, as the Mac's editor says them. */
export class LayoutEditorText {
    // #region Static Variables

    public static readonly title = "Customize Layout";
    public static readonly thisLayout = "This Layout";
    public static readonly undo = "Undo";
    public static readonly redo = "Redo";
    public static readonly done = "Done";
    public static readonly cancel = "Cancel";
    public static readonly reset = "Reset";
    public static readonly defaultLayout = "Default Layout";
    public static readonly resetQuestion = "Replace it with the default layout?";
    public static readonly presets = "Presets";
    public static readonly components = "Components";
    public static readonly actions = "Actions";
    public static readonly searchActions = "Search Actions";
    public static readonly noActions = "No Actions Found";
    public static readonly inLayout = "In the layout";
    public static readonly hint = "Drag onto an edge, or back here to remove";
    public static readonly outdated = "A newer version of Crest arranged this layout, so it can’t be changed here.";
    public static readonly exhausted = "This layout can’t be changed any more.";
    public static readonly hides = "Hide Until Pointed At";
    public static readonly hidesNote = "Slides in over the page from the window’s edge.";
    public static readonly hidesWithSidebar = "Hide with Sidebar";
    public static readonly hidesWithSidebarNote = "Goes when the Sidebar Button hides the sidebar.";
    public static readonly noSidebar = "This layout has no sidebar.";
    public static readonly keptShown = "Not while a corner beside it holds its own pieces.";

    // #endregion

    // #region Actions - Saying

    /** `count` of what `one` names, such as "3 columns". */
    public static count(count: number, one: string): string {
        return `${count} ${one}${count === 1 ? "" : "s"}`;
    }

    /** What `piece` is called: a button by its action, anything else by its kind. */
    public static name(piece: LayoutPiece): string {
        const cells = piece.actions?.cells ?? [];
        return (cells.length === 1 && cells[0]?.command?.title) || piece.kind.title;
    }

    /** Who holds `corner`, by the side or bar it is. */
    public static owner(owner: LayoutCornerOwner, corner: LayoutCorner): string {
        if (owner.holdsPieces) return owner.title;
        return owner.takesFromSide ? corner.bar.title : corner.side.title;
    }

    // #endregion
}

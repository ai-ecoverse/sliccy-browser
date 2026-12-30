import {
    type BrowserCommand,
    type LayoutCorner,
    type LayoutCornerOwner,
    LayoutEdge,
    type LayoutPiece,
} from "@crest/contracts";

/** The layout editor's own words, as the Mac's editor says them. */
export class LayoutEditorText {
    // #region Static Variables

    public static readonly title = "Customize Layout";

    /** Settings' row that opens the editor, and its help. */
    public static readonly settingsRow = "Layout";
    public static readonly settingsHelp = "Customize the window’s layout";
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
    public static readonly aim = "Drop it on an edge, or between pieces";
    public static readonly dropHere = "Drop it here to remove it";
    public static readonly widgetNote = "Shows while it has something";

    /** The card the editor draws while no widget has anything to show. */
    public static readonly widgetSample = {
        owner: "Focus playlist",
        title: "Deep Work, Side A",
        artist: "Lo-fi Radio",
    } as const;

    private static readonly list = new Intl.ListFormat("en", { type: "conjunction" });

    /** The title bar's size, and how it becomes a bar of pieces. */
    public static readonly titleBar = "Window buttons only";
    public static readonly titleBarNote = "Drag a component onto it, or pull its handle down, to give it a row.";

    public static readonly hides = "Hide Until Pointed At";
    private static readonly slidesIn = "Slides in over the page from the window’s edge.";
    private static readonly growsBorder = "Comes down as the window’s top border grows over the page.";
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

    /** What a button of `command` is called: by the command's short name, where it has one. */
    public static action(command: BrowserCommand): string {
        return command.shortTitle ?? command.title;
    }

    /** What `piece` is called: buttons by their actions, anything else by its kind. */
    public static name(piece: LayoutPiece): string {
        const names = (piece.actions?.cells ?? []).flatMap(({ command }) =>
            command ? [LayoutEditorText.action(command)] : [],
        );
        return names.length > 0 ? LayoutEditorText.list.format(names) : piece.kind.title;
    }

    /** How the bar or side at `edge` comes back when it hides: only the top one grows the window's border. */
    public static hidesNote(edge: LayoutEdge): string {
        return edge === LayoutEdge.top ? LayoutEditorText.growsBorder : LayoutEditorText.slidesIn;
    }

    /** Who holds `corner`, by the side or bar it is. */
    public static owner(owner: LayoutCornerOwner, corner: LayoutCorner): string {
        if (owner.holdsPieces) return owner.title;
        return owner.takesFromSide ? corner.bar.title : corner.side.title;
    }

    // #endregion
}

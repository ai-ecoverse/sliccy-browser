import type { CommandSection, LayoutActionSection } from "@crest/contracts";

/** Which of the actions a layout may hold the tray lists, as the Mac's `BrowserLayoutActionShelf`: all, those it holds, or one section's. */
export class LayoutActionShelf {
    // #region Static Variables

    public static readonly everything = new LayoutActionShelf("All Actions", "square.grid.2x2", null, false);
    public static readonly placed = new LayoutActionShelf("In This Layout", "checkmark.circle", null, true);

    // #endregion

    // #region Variables

    public readonly title: string;
    public readonly symbol: string;

    /** The one section it lists, or null for every one. */
    private readonly section: CommandSection | null;

    /** Whether it leaves out the actions the layout doesn't hold. */
    private readonly listsOnlyPlaced: boolean;

    // #endregion

    // #region Constructors

    private constructor(title: string, symbol: string, section: CommandSection | null, listsOnlyPlaced: boolean) {
        this.title = title;
        this.symbol = symbol;
        this.section = section;
        this.listsOnlyPlaced = listsOnlyPlaced;
    }

    // #endregion

    // #region Actions - Listing

    /** The shelf of each section among `offered`. */
    public static sections(offered: readonly LayoutActionSection[]): readonly LayoutActionShelf[] {
        return offered.map(({ section }) => new LayoutActionShelf(section.title, section.symbol, section, false));
    }

    /** Whether it lists what `other` does. */
    public matches(other: LayoutActionShelf): boolean {
        return this.section === other.section && this.listsOnlyPlaced === other.listsOnlyPlaced;
    }

    /** Of `sections`, those with an action it lists, with only those actions. */
    public lists(sections: readonly LayoutActionSection[]): readonly LayoutActionSection[] {
        return sections
            .filter(({ section }) => this.section === null || section === this.section)
            .map(({ section, actions }) => ({
                section,
                actions: this.listsOnlyPlaced ? actions.filter((action) => action.placedId !== null) : actions,
            }))
            .filter(({ actions }) => actions.length > 0);
    }

    // #endregion
}

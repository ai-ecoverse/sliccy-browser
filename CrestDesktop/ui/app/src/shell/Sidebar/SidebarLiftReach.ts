/**
 * Where a sidebar's rows lift and land: the window's sidebar, over its one
 * Space's page and the cards on show, or the Space manager's board, where the
 * Mac's `BrowserSpaceBoardDrag.rows` lifts a row within its card or onto
 * another Space's card and leaves the window where it is.
 */
export class SidebarLiftReach {
    // #region Static Variables

    /** The window's sidebar: the shown Space's page, its Space tiles and the page row's cards. */
    public static readonly sidebar = new SidebarLiftReach(".sidebar:not(.pins-place)", true, false, true);

    /** The Space manager's board: every presented Space's card, and no cards on show to join. */
    public static readonly board = new SidebarLiftReach(".space-board-cards", false, true, false);

    // #endregion

    // #region Variables

    /** The element around a pressed row whose DOM the lift aims in and which keeps the pointer. */
    public readonly area: string;

    /** Whether a lift may join the cards on show as a split, over the page row. */
    public readonly joinsCards: boolean;

    /** Whether a lift reaches every presented Space's page, each tagged with its Space. */
    public readonly spansSpaces: boolean;

    /** Whether a press picks rows into the window's selection, as the window's sidebar does. */
    public readonly selects: boolean;

    // #endregion

    // #region Constructors

    private constructor(area: string, joinsCards: boolean, spansSpaces: boolean, selects: boolean) {
        this.area = area;
        this.joinsCards = joinsCards;
        this.spansSpaces = spansSpaces;
        this.selects = selects;
    }

    // #endregion

    // #region Actions - Reading

    /** The page of each Space a lift from `spaceId` reaches in `area`, by its Space. */
    public pagesIn(area: HTMLElement, spaceId: string): ReadonlyMap<string, HTMLElement> {
        if (!this.spansSpaces)
            return new Map([[spaceId, area.querySelector<HTMLElement>(".space-page:not([aria-hidden])") ?? area]]);
        const pages = [...area.querySelectorAll<HTMLElement>("[data-space-page]")];
        return new Map(pages.map((page) => [page.dataset.spacePage ?? "", page]));
    }

    /**
     * The row of cards a lift from `area` may join, or null for none: the
     * window's own, or the practice's for a lift from the practice's sidebar.
     */
    public cardsBeside(area: HTMLElement): HTMLElement | null {
        if (!this.joinsCards) return null;
        const practice = area.closest("[data-practice-window]");
        return practice
            ? practice.querySelector(".page-columns")
            : document.querySelector(".space-content-page.live .page-columns");
    }

    /** `page` and, where the window's layout stands its pinned tabs apart from it, what holds them. */
    public static partsOf(page: Element): readonly Element[] {
        const spaceId = SidebarLiftReach.spaceOf(page);
        const pins = spaceId && page.ownerDocument.querySelector(`.pins-place[data-pins-of="${spaceId}"]`);
        return pins ? [page, pins] : [page];
    }

    /** The Space whose page holds `element`, or null outside a page tagged with its Space. */
    public static spaceOf(element: Element | null | undefined): string | null {
        return element?.closest<HTMLElement>("[data-space-page]")?.dataset.spacePage ?? null;
    }

    // #endregion
}

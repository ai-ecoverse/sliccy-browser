import type { WindowPalette } from "../palette/WindowPalette.svelte";
import type { RecentTabHold } from "../switcher/RecentTabHold.svelte";
import type { TabPictures } from "../switcher/TabPictures";
import type { WindowQuestions } from "./questions/WindowQuestions.svelte";
import type { WindowSidebar } from "./Sidebar/WindowSidebar.svelte";
import type { WindowChromeLayout } from "./WindowChromeLayout.svelte";
import type { WindowSpaceState } from "./WindowSpaceState.svelte";

/** Coordinates drawing when the window's independent overlays meet. */
export class WindowLayers {
    // #region Variables

    /** The window's context, including whether a shell hosts it. */
    private readonly projection: WindowSpaceState;

    /** The sidebar's current placement. */
    private readonly layout: WindowChromeLayout;

    /** The sidebar's pending dialog. */
    private readonly sidebar: WindowSidebar;

    /** The window's current question, if any. */
    private readonly questions: WindowQuestions;

    /** The overlay palette. */
    private readonly palette: WindowPalette;

    /** The switcher that holds the window's keyboard. */
    private readonly recentTabs: RecentTabHold;

    /** Pictures the sidebar's previews can show. */
    public readonly pictures: TabPictures;

    /** Whether a sidebar hover may show a tab preview. */
    public get enabled(): boolean {
        return (
            !this.layout.sidebar.isCollapsed &&
            !this.palette.isOpen &&
            !this.recentTabs.held &&
            !this.sidebar.dialog &&
            !this.questions.current
        );
    }

    /** Whether download flights show above the content. */
    public get showsDownloadFlights(): boolean {
        return !this.palette.isOpen && !!this.projection.session.shell;
    }

    // #endregion

    // #region Constructors

    /** Shares the window's overlay owners and the sidebar's preview pictures. */
    public constructor(
        projection: WindowSpaceState,
        layout: WindowChromeLayout,
        sidebar: WindowSidebar,
        questions: WindowQuestions,
        palette: WindowPalette,
        recentTabs: RecentTabHold,
        pictures: TabPictures,
    ) {
        this.projection = projection;
        this.layout = layout;
        this.sidebar = sidebar;
        this.questions = questions;
        this.palette = palette;
        this.recentTabs = recentTabs;
        this.pictures = pictures;
    }

    // #endregion
}

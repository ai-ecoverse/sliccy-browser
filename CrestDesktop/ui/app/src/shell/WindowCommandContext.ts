import {
    type CommandContext,
    CommandFront,
    type CommandPageFacts,
    CommandSwitch,
    UtilitySurface,
} from "@crest/contracts";

import { ReadingDirection } from "../core/ReadingDirection";
import type { Session } from "../Session";
import type { UtilityPresentation } from "../utilities/UtilityPresentation.svelte";
import { DeveloperTools } from "./DeveloperTools/DeveloperTools";
import type { WindowExtensionPopups } from "./ExtensionActions/WindowExtensionPopups.svelte";
import type { LayoutEditorState } from "./Layout/Editor/LayoutEditorState.svelte";
import type { PageZoom } from "./PageZoom.svelte";
import type { WindowReaderMode } from "./ReaderMode/WindowReaderMode.svelte";
import type { WindowSidebar } from "./Sidebar/WindowSidebar.svelte";
import type { WindowChromeLayout } from "./WindowChromeLayout.svelte";
import type { WindowContents } from "./WindowContents.svelte";
import type { WindowFindPages } from "./WindowFindPages.svelte";
import type { WindowPeek } from "./WindowPeek.svelte";
import { WindowRegionFocus } from "./WindowRegionFocus";

/**
 * What the core asks of a window with each command, Site Controls action or
 * menu choice it runs there (`CommandContext`): the window; the page the
 * command acts on, a Peek's while one shows over the tab, as the Mac's
 * `commandPage`; the facts about that page only the window knows; which way
 * the window reads; the revision of its sidebar selection; what stands in
 * front of its tab; and what it has turned on.
 */
export class WindowCommandContext {
    // #region Variables

    private readonly session: Session;
    private readonly contents: WindowContents;
    private readonly peek: WindowPeek;
    private readonly sidebar: WindowSidebar;
    private readonly utilities: UtilityPresentation;
    private readonly finds: WindowFindPages;
    private readonly zoom: PageZoom;
    private readonly reader: WindowReaderMode;
    private readonly extensionPopups: WindowExtensionPopups;
    private readonly layoutEditor: LayoutEditorState;

    /** The window's own layout, which is made after this and asked for when a command is. */
    private readonly layout: () => WindowChromeLayout;

    // #endregion

    // #region Constructors

    public constructor(
        session: Session,
        contents: WindowContents,
        peek: WindowPeek,
        sidebar: WindowSidebar,
        utilities: UtilityPresentation,
        finds: WindowFindPages,
        zoom: PageZoom,
        reader: WindowReaderMode,
        extensionPopups: WindowExtensionPopups,
        layoutEditor: LayoutEditorState,
        layout: () => WindowChromeLayout,
    ) {
        this.session = session;
        this.contents = contents;
        this.peek = peek;
        this.sidebar = sidebar;
        this.utilities = utilities;
        this.finds = finds;
        this.zoom = zoom;
        this.reader = reader;
        this.extensionPopups = extensionPopups;
        this.layoutEditor = layoutEditor;
        this.layout = layout;
    }

    // #endregion

    // #region Actions - Context

    /**
     * Settles once the sidebar holds the rows the person picked together last,
     * which stand in front of the tab. Answers whether the picks and the shown
     * tab are still the ones they were, so a command meant for them may run.
     */
    public async settled(): Promise<boolean> {
        const { selection, shownTabId } = this.sidebar;
        if (!selection.isPicking || !selection.isEngaged) return true;
        const expected = selection.revision;
        await selection.settled();
        return !selection.changedSince(expected) && this.sidebar.shownTabId === shownTabId;
    }

    /** The context of a command run in the window now. */
    public current(): CommandContext {
        // Reader acts on the shown tab, even when a Peek receives other page commands.
        const shownPageId = this.contents.page?.id ?? null;
        return this.contextFor(this.peek.commandPageId ?? shownPageId, shownPageId);
    }

    /** The context for a control bound to a specific page. */
    public forPage(pageId: string): CommandContext {
        return this.contextFor(pageId, pageId);
    }

    /** Zooms the page under the pointer, including an unfocused split card. */
    public stepPageZoom(pageId: string, zoomIn: boolean): void {
        this.zoom.step(pageId, zoomIn, () => this.forPage(pageId));
    }

    /** The context of a command run while the palette is open, from anywhere but the palette. */
    public behindPalette(): CommandContext {
        const context = this.current();
        return { ...context, inFront: [CommandFront.palette, ...(context.inFront ?? [])] };
    }

    private contextFor(pageId: string | null, readerPageId: string | null): CommandContext {
        return {
            windowId: this.session.windowId,
            pageId,
            layoutDirection: ReadingDirection.current,
            pageFacts: this.facts(pageId, readerPageId),
            selectionRevision: this.sidebar.selection.revision,
            folderTitles: null,
            spaceId: null,
            inFront: this.standing(),
            fromKeys: false,
            on: this.turnedOn(pageId),
        };
    }

    /** Cycles focus through this window's live regions. */
    public focusRegion(backwards: boolean): void {
        void WindowRegionFocus.move(this.sidebar, backwards);
    }

    /** What stands in front of the tab, but for the palette, which its owner adds. */
    private standing(): CommandFront[] {
        const standing: CommandFront[] = [];
        if (this.layoutEditor.isPresented) standing.push(CommandFront.layoutEditor);
        if (this.utilities.hasSearch) standing.push(CommandFront.librarySearch);
        if (this.peek.isShown) standing.push(CommandFront.peek);
        if (this.sidebar.input?.standsInFront) standing.push(CommandFront.sidebarSelection);
        return standing;
    }

    /** What the window has on, the capture of the page `pageId` included. */
    private turnedOn(pageId: string | null): CommandSwitch[] {
        const [layout, { surface }] = [this.layout(), this.utilities];
        const on: CommandSwitch[] = [];
        if (layout.sidebar.isDocked) on.push(CommandSwitch.sidebar);
        if (layout.showsPageOnly) on.push(CommandSwitch.pageOnly);
        if (this.layoutEditor.isPresented) on.push(CommandSwitch.layoutEditor);
        if (surface !== null) on.push(CommandSwitch.library);
        if (surface === UtilitySurface.history) on.push(CommandSwitch.history);
        if (surface === UtilitySurface.archive) on.push(CommandSwitch.archive);
        if (surface === UtilitySurface.downloads) on.push(CommandSwitch.downloads);
        if (DeveloperTools.of(this.session).selectsCapture(pageId)) on.push(CommandSwitch.capture);
        return on;
    }

    /** What only the window knows of the page `pageId` and of itself. */
    private facts(pageId: string | null, readerPageId: string | null): CommandPageFacts {
        const page = pageId ? this.session.core.state.pages.get(pageId) : undefined;
        const hasDocument = !!page && page.live.url !== null;
        const reader = this.reader.state(readerPageId);
        return {
            hasDocument,
            currentZoom: pageId ? this.zoom.factor(pageId) : null,
            canToggleReaderMode: reader.canToggle,
            isReaderModeActive: reader.isActive,
            canFindAgain: pageId !== null && this.finds.canFindAgain(pageId),
            ...DeveloperTools.of(this.session).facts(pageId),
            canOpenNextExtension: this.extensionPopups.canOpen(pageId),
            canAddToHomeScreen: false,
            canHideToolbar: false,
            lacksToolbarRoom: false,
        };
    }

    // #endregion
}

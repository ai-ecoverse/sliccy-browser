import { tick } from "svelte";

import {
    type BrandColor,
    ClearCurrentTabs,
    type FolderState,
    MenuLabel,
    NameSplit,
    RenameFolder,
    RenameTab,
    SetSplitIcon,
    SidebarChromeLabel,
    type SpaceState,
    SplitGroupStateTexts,
    TabPlacement,
    type TabState,
    TintSplit,
} from "@crest/contracts";

import type { Session } from "../../Session";
import { FolderDeletion } from "../FolderDeletion";
import type { HeldModifiers } from "../HeldModifiers.svelte";
import type { WindowQuestions } from "../questions/WindowQuestions.svelte";
import type { WindowContents } from "../WindowContents.svelte";
import { SidebarElements } from "./SidebarElements";
import type { SidebarInput } from "./SidebarInput.svelte";
import { SidebarItem } from "./SidebarItem";
import { SidebarLiftReach } from "./SidebarLiftReach";
import { SidebarMultiSelection } from "./SidebarMultiSelection.svelte";
import { type SidebarProjection, VisibleSidebar } from "./VisibleSidebar.svelte";

// #region Types

/** What can stand in front of the shown tab, which Close closes before the tab. */
export interface TabCover {
    readonly isShown: boolean;
}

/**
 * A rename the sidebar asks for over the page, as what it names has no room
 * for a field of its own: a pinned tile, or a row down a rail.
 */
export interface SidebarDialog {
    /** The Space of the tab, folder or split it renames, which another Space shown puts away. */
    readonly spaceId: string;
    readonly heading: string;
    readonly fieldLabel: string;
    /** The title it starts from. */
    readonly title: string;
    rename(title: string): void;
}

/** The sidebar's motion between docked, floating and hidden, which its slot runs. */
export interface SidebarMotion {
    /** Whether the sidebar is docked, or on its way there. */
    readonly docks: boolean;
    /** The sidebar's own button: floats a docked sidebar, and docks a floating or hidden one. */
    toggle(): void;
    /** Reveals the sidebar independently of the pointer's reveal strip. */
    revealNow(): void;
    /** Reveals the sidebar for a field about to take the keyboard, and keeps it out until the field has it. */
    revealForField(): void;
    /** Shows the sidebar after switching Spaces with a keyboard shortcut. */
    revealForSpaceShortcut(): void;
}

/** A folder whose icon or colour is being chosen, in a popover beside its row. */
export interface FolderLookChoice {
    readonly folderId: string;
    readonly choosesColor: boolean;
    readonly anchor: DOMRect;
}

/** A tab whose icon is being chosen, in a popover beside its row or tile. */
export interface TabLookChoice {
    readonly tabId: string;
    readonly anchor: DOMRect;
}

/** A split whose icon or colour is being chosen, in a popover beside its header. */
export interface SplitLookChoice {
    readonly groupId: string;
    readonly choosesColor: boolean;
    readonly anchor: DOMRect;
}

/** The Getting Started practice whose own window reuses the sidebar. */
export interface PracticeSidebar {
    openExampleTab(): void;
}

// #endregion

/**
 * A window's sidebar as the rest of the window reaches it, as the Mac's
 * sidebar answers its window: showing and hiding it, renaming a tab,
 * folder or split in place, the popovers that choose a folder's, tab's or
 * split's look, the questions it asks over the page, and its selection. Each belongs to the
 * Space the window shows, so a request for another Space is let go.
 */
export class WindowSidebar {
    // #region Variables

    private readonly session: Session;
    private readonly questions: WindowQuestions;
    private readonly contents: WindowContents;
    /** Whose rows the sidebar renames: the shown Space's, or every presented Space's on the Space manager's board. */
    private readonly reach: SidebarLiftReach;

    /** The modifier keys held in the window now, which Clear beside the open tabs reads. */
    public readonly modifiers: HeldModifiers;

    /** The window's selection, which a command's context carries the revision of. */
    public readonly selection: SidebarMultiSelection;

    /** The rows and ordered units for this window. */
    public readonly visibility: VisibleSidebar;

    /** Mounted row elements for focus and popover placement. */
    public readonly elements: SidebarElements;

    /** The projection of the active Space. */
    public projection: SidebarProjection | null;

    private selectionSpace: string | null;

    /** The sidebar's motion between docked, floating and hidden, once it is on screen. */
    public readonly morph: { current: SidebarMotion | null } = { current: null };

    /** The sidebar's element while it is on screen, whose rows say what can be selected. */
    public element = $state<HTMLElement | null>(null);

    /** The keys and presses of the sidebar while it is mounted. */
    public input = $state.raw<SidebarInput | null>(null);

    /** The tab being renamed in place, or null. */
    public renamedTab = $state<string | null>(null);

    /** The folder being renamed in place, or null. */
    public renamedFolder = $state<string | null>(null);

    /** The Space of the tab or folder being renamed in place, or null. */
    public renamedSpace = $state<string | null>(null);

    /** The split whose header is being renamed in place, or null. */
    public renamedSplit = $state<string | null>(null);

    /** The folder whose look is being chosen, or null. */
    public folderLook = $state.raw<FolderLookChoice | null>(null);

    /** The tab whose icon is being chosen, or null. */
    public tabLook = $state.raw<TabLookChoice | null>(null);

    /** The split whose icon or colour is being chosen, or null. */
    public splitLook = $state.raw<SplitLookChoice | null>(null);

    /** Whether the rows have room to rename in place, which a rail's icons don't. */
    public hasRoomForFields = true;

    /** The question the sidebar asks over the page, or null. */
    public dialog = $state.raw<SidebarDialog | null>(null);

    /** The window's Peek, which stands in front of the shown tab, once the window has one. */
    public tabCover: TabCover | null = null;

    /** Whether the window's keys act on this sidebar's tabs at all, which they never do on the guide's practice ones. */
    public keysActHere = true;

    /** Whether Close, run by its keys now, closes the tab the window shows, with nothing to close before it. */
    public get closesShownTab(): boolean {
        return !this.selection.isEngaged && this.pageKeysActOnShownTab;
    }

    /**
     * Whether the keys of a page's command act on the shown tab's page now,
     * rather than on a Peek over it. Reader, content blocking and Open
     * Location reach the tab under a Peek, so their keys always do.
     */
    public get pageKeysActOnShownTab(): boolean {
        return this.keysActHere && !this.tabCover?.isShown;
    }

    /** Whether a tab, folder or split is being renamed. */
    public get isRenaming(): boolean {
        return this.renamedTab !== null || this.renamedFolder !== null || this.renamedSplit !== null;
    }

    /** The Space the window shows, whose sidebar this is, or null before it shows one. */
    public get spaceId(): string | null {
        return this.contents.space?.id ?? null;
    }

    /** The Space and selected tab this window draws. */
    public get space(): SpaceState | undefined {
        return this.contents.space;
    }

    /** The tab shown in this Space. */
    public get shownTabId(): string | null {
        return this.contents.tabId;
    }

    // #endregion

    // #region Constructors

    /**
     * The sidebar of the window open over `session`, which asks its questions
     * on that window's `questions` and reaches the rows `reach` says.
     */
    public constructor(
        session: Session,
        contents: WindowContents,
        modifiers: HeldModifiers,
        questions: WindowQuestions,
        reach: SidebarLiftReach = SidebarLiftReach.sidebar,
    ) {
        this.session = session;
        this.questions = questions;
        this.contents = contents;
        this.reach = reach;
        this.modifiers = modifiers;
        this.visibility = new VisibleSidebar();
        this.selection = new SidebarMultiSelection(session.core);
        this.elements = new SidebarElements();
        this.projection = $state.raw<SidebarProjection | null>(null);
        this.selectionSpace = null;
    }

    // #endregion

    // #region Actions - Presentation

    /** Hides a docked sidebar, or docks a floating or hidden one, as Ctrl+S does. */
    public togglePresentation(): void {
        this.morph.current?.toggle();
    }

    /** Reveals the sidebar for keyboard focus. */
    public revealForFocus(): void {
        this.morph.current?.revealNow();
    }

    /** Shows the sidebar temporarily after a Space shortcut, if enabled. */
    public revealForSpaceShortcut(): void {
        this.morph.current?.revealForSpaceShortcut();
    }

    /** Reveals the tab after its row has drawn, if the window still shows it. */
    public async revealTab(spaceId: string, tabId: string): Promise<void> {
        await tick();
        if (this.spaceId === spaceId && this.shownTabId === tabId) this.elements.reveal(SidebarItem.tab(tabId));
    }

    // #endregion

    // #region Actions - Renaming

    /** Starts renaming a tab where it stands, or in a dialog where it has no room for a field, as a pinned tile. */
    public renameTab(spaceId: string, tabId: string): void {
        const tab = this.renamable(spaceId)?.tabs.find((candidate) => candidate.id === tabId);
        if (!tab) return;
        if (tab.placement === TabPlacement.pinned || !this.hasRoomForFields) {
            const { workspaceId } = this.session;
            this.ask({
                spaceId,
                heading: SidebarChromeLabel.renameTab.text,
                fieldLabel: SidebarChromeLabel.tabName.text,
                title: tab.displayTitle,
                rename: (title) => this.send(RenameTab({ workspaceId, spaceId, tabId, title })),
            });
            return;
        }
        this.beginInPlace();
        this.renamedTab = tabId;
        this.renamedSpace = spaceId;
    }

    /** Starts renaming a folder where it stands, or in a dialog where it has no room for a field. */
    public renameFolder(spaceId: string, folderId: string): void {
        const folder = this.renamable(spaceId)?.folders.find((candidate) => candidate.id === folderId);
        if (!folder) return;
        if (!this.hasRoomForFields) {
            const { workspaceId } = this.session;
            this.ask({
                spaceId,
                heading: folder.isGroup ? MenuLabel.renameGroup.text : MenuLabel.renameFolder.text,
                fieldLabel: folder.isGroup ? SidebarChromeLabel.groupName.text : SidebarChromeLabel.folderName.text,
                title: folder.title,
                rename: (title) => this.send(RenameFolder({ workspaceId, spaceId, folderId, title })),
            });
            return;
        }
        this.beginInPlace();
        this.renamedFolder = folderId;
        this.renamedSpace = spaceId;
    }

    /**
     * Starts renaming a split in its header, as the Mac's
     * BrowserSidebarSplitGroupHeader does, or in a dialog where that has no
     * room for a field.
     */
    public renameSplitGroup(spaceId: string, groupId: string): void {
        if (!this.shows(spaceId)) return;
        if (!this.hasRoomForFields) {
            const group = this.space?.splitGroups.find((candidate) => candidate.id === groupId);
            this.ask({
                spaceId,
                heading: SidebarChromeLabel.splitViewName.text,
                fieldLabel: SidebarChromeLabel.splitViewName.text,
                title: group?.displayTitle ?? SplitGroupStateTexts.defaultTitle.text,
                rename: (title) => this.nameSplit(spaceId, groupId, title),
            });
            return;
        }
        this.beginInPlace();
        this.renamedSplit = groupId;
    }

    /** Makes way for a field in a row, with a hiding sidebar out: its menu may have closed past the card, which lets it go. */
    private beginInPlace(): void {
        this.morph.current?.revealForField();
        this.endRename();
    }

    /** Ends the split's rename, naming it `name`, or its default name when `name` is blank, unless the person let it go. */
    public finishSplitRename(name: string | null): void {
        const space = this.contents.space;
        const groupId = this.renamedSplit;
        this.renamedSplit = null;
        if (!space || groupId === null || name === null) return;
        this.nameSplit(space.id, groupId, name);
    }

    private nameSplit(spaceId: string, groupId: string, name: string): void {
        const { workspaceId } = this.session;
        this.send(NameSplit({ workspaceId, spaceId, groupId, name: name.trim() || null }));
    }

    /** Ends the rename under way, giving its tab or folder `title` unless the person let it go. */
    public finishRename(title: string | null): void {
        const spaceId = this.renamedSpace;
        const tabId = this.renamedTab;
        const folderId = this.renamedFolder;
        this.endRename();
        if (spaceId === null || title === null) return;
        const { workspaceId } = this.session;
        if (tabId !== null) this.send(RenameTab({ workspaceId, spaceId, tabId, title }));
        if (folderId !== null) this.send(RenameFolder({ workspaceId, spaceId, folderId, title }));
    }

    /** Lets a rename go as another Space than `spaceId` comes to show, in its row or its dialog. */
    public showsSpace(spaceId: string): void {
        this.endRename();
        if (this.dialog && this.dialog.spaceId !== spaceId) this.answered();
    }

    /** Lets a rename in a row go without renaming. */
    public endRename(): void {
        this.renamedTab = null;
        this.renamedFolder = null;
        this.renamedSpace = null;
        this.renamedSplit = null;
    }

    /**
     * The Space whose rows a rename may start in: the Space the window shows,
     * or on the Space manager's board any presented Space, as each card acts
     * as the shown one (the Mac's `sidebarSpaceActsAsShown`).
     */
    private renamable(spaceId: string): SpaceState | undefined {
        const shown = this.contents.space;
        if (shown?.id === spaceId) return shown;
        if (!this.reach.spansSpaces) return undefined;
        return this.session.core.state.workspaces.get(this.session.workspaceId)?.spaces.get(spaceId);
    }

    // #endregion

    // #region Actions - Looks

    /** Opens the popover that chooses a folder's colour, or its icon, beside its row. */
    public chooseFolderLook(spaceId: string, folderId: string, choosesColor: boolean): void {
        const row = this.shows(spaceId) ? this.elements.row(SidebarItem.folder(folderId)) : undefined;
        if (row) this.folderLook = { folderId, choosesColor, anchor: row.getBoundingClientRect() };
    }

    /** Opens the popover that chooses a tab's icon, beside its row or tile. */
    public chooseTabIcon(spaceId: string, tabId: string): void {
        const row = this.shows(spaceId) ? this.elements.row(SidebarItem.tab(tabId)) : undefined;
        if (row) this.tabLook = { tabId, anchor: row.getBoundingClientRect() };
    }

    /** Opens the popover that chooses a split's colour, or its icon, beside its header. */
    public chooseSplitLook(spaceId: string, groupId: string, choosesColor: boolean): void {
        const header = this.shows(spaceId) ? this.elements.row(groupId) : undefined;
        if (header) this.splitLook = { groupId, choosesColor, anchor: header.getBoundingClientRect() };
    }

    /** Where the popover choosing split `groupId`'s colour stands, while it shows. */
    public splitColorAnchor(groupId: string): DOMRect | null {
        const look = this.splitLook;
        return look?.groupId === groupId && look.choosesColor ? look.anchor : null;
    }

    /** Where the popover choosing split `groupId`'s icon stands, while it shows. */
    public splitIconAnchor(groupId: string): DOMRect | null {
        const look = this.splitLook;
        return look?.groupId === groupId && !look.choosesColor ? look.anchor : null;
    }

    /** Gives the split `tint`, or its default colour for null. */
    public tintSplit(groupId: string, tint: BrandColor | null): void {
        const spaceId = this.spaceId;
        if (spaceId) this.send(TintSplit({ workspaceId: this.session.workspaceId, spaceId, groupId, tint }));
    }

    /** Gives the split `emoji` for its icon, or its members' stacked icons for null, and closes the popover. */
    public setSplitIcon(groupId: string, emoji: string | null): void {
        const spaceId = this.spaceId;
        if (spaceId) this.send(SetSplitIcon({ workspaceId: this.session.workspaceId, spaceId, groupId, emoji }));
        this.closeSplitLook();
    }

    public closeFolderLook(): void {
        this.folderLook = null;
    }

    public closeTabLook(): void {
        this.tabLook = null;
    }

    public closeSplitLook(): void {
        this.splitLook = null;
    }

    // #endregion

    // #region Actions - Questions

    /** Asks `dialog` over the page. */
    public ask(dialog: SidebarDialog): void {
        this.dialog = dialog;
    }

    /** The question the sidebar asked has its answer. */
    public answered(): void {
        this.dialog = null;
    }

    /** Asks the person, on the window's question sheet, to confirm deleting a folder and what it holds. */
    public confirmDeleteFolder(spaceId: string, folderId: string): void {
        const folder = this.shows(spaceId)
            ? this.contents.space?.folders.find((candidate) => candidate.id === folderId)
            : undefined;
        if (folder) void FolderDeletion.ask(this.session, this.questions, spaceId, folder);
    }

    // #endregion

    // #region Actions - Selection

    /** Binds selection to this Space's projected rows, or no units while they are unavailable. */
    public present(spaceId: string, projection: SidebarProjection, selectable: boolean): void {
        if (this.selectionSpace !== spaceId) {
            this.selectionSpace = spaceId;
            this.selection.clear();
        }
        this.projection = projection;
        this.selection.reconcile(selectable ? projection : null);
    }

    /** Archives the Current tabs from the seam, optionally keeping the shown tab and split. */
    public clearCurrentTabs(spaceId: string, all: boolean): void {
        if (!this.shows(spaceId)) return;
        void this.performClearCurrentTabs(spaceId, all);
    }

    private async performClearCurrentTabs(spaceId: string, all: boolean): Promise<void> {
        const clearId = crypto.randomUUID();
        await this.session.core.sendQuietly(
            ClearCurrentTabs({
                workspaceId: this.session.workspaceId,
                windowId: this.session.windowId,
                spaceId,
                clearId,
                keptTabId: all ? null : this.shownTabId,
            }),
        );
    }

    /** Selects this folder quietly before the disclosure starts. */
    public selectFolder(folderId: string): void {
        this.selection.click(SidebarItem.folder(folderId), false, false, null);
    }

    /** A held item draws a mark when no folder above it already draws one. */
    public marked(
        item: string,
        tabs: ReadonlyMap<string, TabState>,
        folders: ReadonlyMap<string, FolderState>,
    ): boolean {
        if (!this.selection.contains(item)) return false;
        const { kind, id } = SidebarItem.parts(item);
        const seen = new Set<string>();
        for (
            let parent = kind.opensList ? folders.get(id)?.parentId : tabs.get(id)?.folderId;
            parent && !seen.has(parent);
            parent = folders.get(parent)?.parentId
        ) {
            if (this.selection.contains(SidebarItem.folder(parent))) return false;
            seen.add(parent);
        }
        return true;
    }

    /** Selects visible tab units in the requested sections, or all visible items. */
    public selectAll(spaceId: string, sections: readonly TabPlacement[] | null): void {
        if (!this.shows(spaceId)) return;
        const units = this.selection.units;
        const tabSections = this.projection?.tabSections;
        this.selection.selectAll(
            sections
                ? units.filter((unit) =>
                      unit.every((item) => {
                          const section = tabSections?.get(item);
                          return section !== undefined && sections.includes(section);
                      }),
                  )
                : units,
        );
    }

    /** Lets the selection go, unless it changed since revision `expected`. */
    public clearSelection(spaceId: string, expected: number | null): void {
        if (this.shows(spaceId)) this.selection.clear(expected);
    }

    /** Adds a tab's row to the selection, as Ctrl-click does. */
    public addTabToSelection(spaceId: string, tabId: string): void {
        if (this.shows(spaceId)) this.add(SidebarItem.tab(tabId));
    }

    /** Adds a folder's row to the selection, as Ctrl-click does. */
    public addFolderToSelection(spaceId: string, folderId: string): void {
        if (this.shows(spaceId)) this.add(SidebarItem.folder(folderId));
    }

    /** Selects what an action left selected, unless the selection changed since revision `expected`. */
    public reselect(
        spaceId: string,
        tabIds: readonly string[],
        folderIds: readonly string[],
        expected: number | null,
    ): void {
        if (!this.shows(spaceId) || this.selection.changedSince(expected)) return;
        const units: string[][] = [
            ...folderIds.map((id) => [SidebarItem.folder(id)]),
            ...tabIds.map((id) => [SidebarItem.tab(id)]),
        ];
        if (units.length > 0) this.selection.selectAll(units);
        else this.selection.clear();
    }

    private add(item: string): void {
        const active = this.contents.tabId ? SidebarItem.tab(this.contents.tabId) : null;
        this.selection.add(item, active);
    }

    // #endregion

    // #region Actions - Space

    private shows(spaceId: string): boolean {
        return this.contents.space?.id === spaceId;
    }

    private send(intent: Parameters<Session["core"]["send"]>[0]): void {
        // A refusal changes nothing: the tab or folder went meanwhile.
        void this.session.core.send(intent).catch(() => undefined);
    }

    // #endregion
}

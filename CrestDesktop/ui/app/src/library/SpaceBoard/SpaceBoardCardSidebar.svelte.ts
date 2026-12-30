import {
    BrowserCommand,
    CollapseFolder,
    ExpandSavedTabs,
    FolderMenuChoice,
    type FolderState,
    PagePhase,
    ShowTab,
    SidebarChromeLabel,
    type SpaceState,
    TabMenuAction,
    TabMenuChoice,
    TabPlacement,
    type TabState,
    TextFormat,
} from "@crest/contracts";

import { SpecialKey } from "../../core/SpecialKey";
import { residentNativeTabs } from "../../native-tabs";
import type { Session } from "../../Session";
import { FolderClosing } from "../../shell/Sidebar/FolderClosing";
import type { SidebarInput } from "../../shell/Sidebar/SidebarInput.svelte";
import { SidebarItem } from "../../shell/Sidebar/SidebarItem";
import type { SidebarMenus } from "../../shell/Sidebar/SidebarMenus";
import type { SidebarModel } from "../../shell/Sidebar/SidebarModel.svelte";
import type { SidebarPageOwner } from "../../shell/Sidebar/SidebarPageOwner";
import { type SidebarPageHost, SidebarPageView } from "../../shell/Sidebar/SidebarPageView";
import type { WindowSidebar } from "../../shell/Sidebar/WindowSidebar.svelte";
import { TabStatusPresentation } from "../../shell/TabStatus/TabStatusPresentation.svelte";
import { SpaceAccess } from "../../spaces/SpaceAccess";

// #region Types

/** What every card's page shares on the board: the board's own sidebar, menus and lift, and the window's pages. */
export interface SpaceBoardSidebarSource {
    readonly session: Session;
    readonly owner: WindowSidebar;
    readonly menus: SidebarMenus;
    readonly input: SidebarInput;
    /** Each tab's live page in this window, by tab. */
    readonly pagesByTab: ReadonlyMap<string, string>;
    /** The tab the window shows in each Space, which a card marks as its shown tab. */
    readonly shownTabs: ReadonlyMap<string, string>;
}

// #endregion

/**
 * What a card's page of the sidebar reads and acts through, as the Mac's
 * `BrowserSpaceBoardCard` builds its `BrowserSidebarContext`: the Space's own
 * page, acting as shown (`sidebarSpaceActsAsShown`), whose rows act on the
 * card's Space and never simply the one the window shows. Opening a tab shows
 * it in its Space, which closes the Space manager onto it; the page offers no
 * new tab (`opensNewTabs`), no pinned extensions and no window's selection,
 * and its rows lift with the board's own lift, within the card or onto
 * another Space's card.
 */
export class SpaceBoardCardSidebar implements SidebarPageOwner, SidebarPageHost {
    // #region Variables

    private readonly source: SpaceBoardSidebarSource;
    private readonly card: () => SpaceState;
    private readonly text = TextFormat.shared;

    public readonly utilities = null;
    public readonly libraryHeadsWithSearch = false;

    /** A new tab would take the person out of the Space manager (Mac `capabilities.opensNewTabs = false`). */
    public readonly opensNewTabs = false;

    public readonly captionsSavedTabs = false;

    /** A card keeps the Space's own pieces in their usual order, whatever the window's layout does with them. */
    public readonly layout = null;

    public readonly extensionPageKey = "";

    public get owner(): WindowSidebar {
        return this.source.owner;
    }

    public get menus(): SidebarMenus {
        return this.source.menus;
    }

    public get input(): SidebarInput {
        return this.source.input;
    }

    public get newTabLabel(): string {
        return BrowserCommand.newTab.title;
    }

    public get savedCaption(): string {
        return TabPlacement.saved.title;
    }

    public get privateSpaceLabel(): string {
        return SidebarChromeLabel.privateSpace.text;
    }

    public get spaceActionsLabel(): string {
        return SidebarChromeLabel.spaceActions.text;
    }

    private get space(): SpaceState {
        return this.card();
    }

    private get session(): Session {
        return this.source.session;
    }

    /** The card's tabs, by id. */
    private readonly tabs = $derived.by(() => new Map(this.card().tabs.map((tab) => [tab.id, tab])));

    /** The card's folders, by id. */
    private readonly folders = $derived.by(() => new Map(this.card().folders.map((folder) => [folder.id, folder])));

    /** The tabs resident without an engine page: the native views. */
    private readonly residents = $derived.by(() => {
        this.session.coreVersion;
        return new Set([...this.source.pagesByTab.keys(), ...residentNativeTabs]);
    });

    /** The card's rows, as the board's sidebar keeps each Space's. */
    private readonly rows = $derived.by(() => {
        const space = this.card();
        return this.owner.visibility.project(
            space,
            this.source.shownTabs.get(space.id) ?? null,
            this.residents,
            space.settings.isSavedTabsExpanded,
        );
    });

    /** Whether the card's Space is locked. */
    private readonly locked = $derived.by(() => {
        this.session.coreVersion;
        return SpaceAccess.shared.isLocked(this.session.core, this.card());
    });

    // #endregion

    // #region Constructors

    /** The page of the card whose Space `card` reads, on the board `source` describes. */
    public constructor(source: SpaceBoardSidebarSource, card: () => SpaceState) {
        this.source = source;
        this.card = card;
    }

    // #endregion

    // #region Actions - Page Views

    /** The card's page, which acts as the shown one whatever Space the window shows. */
    public pageView(space: SpaceState): SidebarPageView {
        const shownTabId = this.source.shownTabs.get(space.id) ?? null;
        const cards = this.session.state.windows
            .get(this.session.windowId)
            ?.cards.find((candidate) => candidate.spaceId === space.id);
        // The board's sidebar renames a row in place on its own Space's card.
        const renames = this.owner.renamedSpace === space.id;
        return new SidebarPageView(
            this,
            space,
            this.tabs,
            this.folders,
            shownTabId,
            this.rows,
            true,
            cards,
            this.input.drag.current,
            renames ? this.owner.renamedTab : null,
            renames ? this.owner.renamedFolder : null,
            this.input.shaken,
            space.settings.isSavedTabsExpanded,
            false,
            false,
            false,
            this.locked,
        );
    }

    /** A card's rows offer no trailing controls, which act through the window's sidebar. */
    public rowSidebar(): SidebarModel | undefined {
        return undefined;
    }

    public isMarked(): boolean {
        return false;
    }

    public isHeld(): boolean {
        return false;
    }

    /** A card picks no rows: assistive technology hears its shown tab as selected. */
    public isAnnouncedSelected(_item: string, isShown: boolean): boolean {
        return isShown;
    }

    /** Whether the board's lift takes the row out of its list. */
    public isLifted(rowId: string): boolean {
        return this.input.drag.hides(rowId);
    }

    /** Whether the board's lift aims at the gap in this card's list, its own Space's when the gap names none. */
    public isGapAt(section: TabPlacement, folderId: string | null, beforeRow: string | null): boolean {
        const gap = this.input.drag.current?.gap;
        if (!gap || gap.section !== section || gap.folderId !== folderId || gap.beforeRowId !== beforeRow) return false;
        return (gap.spaceId ?? this.input.drag.liftedSpaceId) === this.space.id;
    }

    public residesWithoutPage(tabId: string): boolean {
        this.session.coreVersion;
        return residentNativeTabs.has(tabId);
    }

    public isTabLoaded(tabId: string): boolean {
        if (this.residesWithoutPage(tabId)) return true;
        const pageId = this.source.pagesByTab.get(tabId) ?? null;
        return pageId !== null && this.session.state.pages.get(pageId)?.phase === PagePhase.live;
    }

    public savedTabsAriaLabel(space: SpaceState): string {
        return this.text.format(SidebarChromeLabel.savedTabsLabel.text, [space.settings.name]);
    }

    public savedTabsDescription(expanded: boolean): string {
        return expanded ? SidebarChromeLabel.collapsesSavedTabs.text : SidebarChromeLabel.expandsSavedTabs.text;
    }

    public tileTitle(tab: TabState): string | undefined {
        return this.session.appearance.current.previewsTabsOnHover ? undefined : tab.displayTitle;
    }

    public tabLoading(pageId: string | null): boolean {
        return pageId !== null && this.session.state.pages.get(pageId)?.live.isLoading === true;
    }

    public pinnedDescription(loaded: boolean, pageId: string | null, tabId: string): string {
        return TabStatusPresentation.pinnedDescription(this.session, pageId, loaded, this.space.id, tabId);
    }

    // #endregion

    // #region Actions - Interaction

    /** The card offers no new tab. */
    public openNewTab(): void {}

    public toggleSavedTabs(space: SpaceState): void {
        void this.session.core
            .send(
                ExpandSavedTabs({
                    workspaceId: this.session.workspaceId,
                    spaceId: space.id,
                    isExpanded: !space.settings.isSavedTabsExpanded,
                }),
            )
            .catch(() => undefined);
    }

    public pressFolder(
        folderId: string,
        renaming: boolean,
        event: PointerEvent & { currentTarget: HTMLElement },
    ): void {
        if (!renaming) this.input.press(SidebarItem.folder(folderId), event);
    }

    /** Opens or closes the folder in the card's Space, including one drawn inside a retained path. */
    public toggleFolder(folder: FolderState, event: MouseEvent | KeyboardEvent): void {
        if (!this.input.activates(event)) return;
        const rows = this.rows;
        const opens = !rows.expanded.has(folder.id);
        if (rows.inherited.has(folder.id)) this.owner.visibility.setOverride(folder.id, opens);
        if (folder.isCollapsed !== opens) return;
        void this.session.core
            .send(
                CollapseFolder({
                    workspaceId: this.session.workspaceId,
                    spaceId: this.space.id,
                    folderId: folder.id,
                    collapsed: !opens,
                }),
            )
            .catch(() => undefined);
    }

    public folderHasTabsToClose(view: SidebarPageView, folder: FolderState): boolean {
        const tabIds = view.rows.folderMembers.get(folder.id) ?? [];
        return FolderClosing.of(folder).hasTabsToClose(tabIds, (tabId) => this.isTabLoaded(tabId));
    }

    public closeFolderTabs(view: SidebarPageView, folder: FolderState): void {
        if (!this.folderHasTabsToClose(view, folder)) return;
        this.menus.presenter.choose(
            FolderMenuChoice({
                workspaceId: this.session.workspaceId,
                spaceId: this.space.id,
                folderId: folder.id,
                action: FolderClosing.of(folder).action,
            }),
        );
    }

    public folderContextMenu(folderId: string, event: MouseEvent): void {
        this.menus.folder(event, this.space.id, folderId);
    }

    public activatesRow(event: MouseEvent | KeyboardEvent): boolean {
        return this.input.activates(event);
    }

    public pressTab(tabId: string, renaming: boolean, event: PointerEvent & { currentTarget: HTMLElement }): void {
        if (!renaming) this.input.press(SidebarItem.tab(tabId), event);
    }

    /** Shows the tab in its Space, which closes the Space manager onto it, as the Mac's `showTab(_:in:)`. */
    public activateTab(tabId: string, event: MouseEvent | KeyboardEvent): void {
        if (this.input.activates(event)) this.show(tabId);
    }

    /** Shows the tab in this card's Space, as a status badge's action asks. */
    public showTab(tabId: string): void {
        this.show(tabId);
    }

    public tabContextMenu(tabId: string, event: MouseEvent): void {
        this.menus.tab(event, this.space.id, tabId);
    }

    public pressPinnedKey(event: KeyboardEvent): void {
        if (event.target !== event.currentTarget) return;
        if (!SpecialKey.returnKey.matches(event) && !SpecialKey.space.matches(event)) return;
        if (event.ctrlKey || event.altKey || event.metaKey || event.shiftKey) return;
        event.preventDefault();
        if (event.currentTarget instanceof HTMLElement) event.currentTarget.click();
    }

    /** Returns a tab to its saved address and shows it, as the sidebar's double-click does. */
    public returnToSavedLocation(tabId: string, event: MouseEvent): boolean {
        if (!this.input.activates(event) || this.locked || !this.tabs.get(tabId)?.isAwayFromSavedAddress) return false;
        this.menus.presenter.choose(
            TabMenuChoice({
                workspaceId: this.session.workspaceId,
                spaceId: this.space.id,
                tabId,
                action: TabMenuAction.returnToSavedUrl,
                isNativeResident: residentNativeTabs.has(tabId),
            }),
        );
        this.show(tabId);
        return true;
    }

    /** A card's tiles take no middle click, which acts through the window's sidebar. */
    public pinnedAuxClick(): void {}

    public spaceActions(anchor: HTMLElement): void {
        this.menus.spaceActions(anchor, this.space.id);
    }

    public backgroundContextMenu(event: MouseEvent): void {
        this.menus.background(event, this.space.id);
    }

    /** A card's empty space opens no new tab. */
    public doubleClickBackground(): void {}

    private show(tabId: string): void {
        const { windowId } = this.session;
        void this.session.core.send(ShowTab({ windowId, spaceId: this.space.id, tabId })).catch(() => undefined);
    }

    // #endregion
}

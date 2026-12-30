import type { FolderState, LayoutEdgePlacement, SpaceState, TabState } from "@crest/contracts";

import type { UtilityPresentation } from "../../utilities/UtilityPresentation.svelte";
import type { LayoutPieces } from "../Layout/LayoutPieces.svelte";
import type { SidebarInput } from "./SidebarInput.svelte";
import type { SidebarMenus } from "./SidebarMenus";
import type { SidebarModel } from "./SidebarModel.svelte";
import type { SidebarPageView } from "./SidebarPageView";
import type { WindowSidebar } from "./WindowSidebar.svelte";

// #region Types

/** How the window's layout stands a Space's own pieces: down the side that holds its tabs, or across a bar. */
export interface SidebarPageLayout {
    readonly pieces: LayoutPieces;
    /** The side the page stands in, or null across a bar. */
    readonly side: LayoutEdgePlacement | null;
}

// #endregion

/**
 * What one Space's page of the sidebar reads and acts through, as the Mac's
 * `BrowserSidebarContext` is for `BrowserSidebarSpacePage`: the window's
 * sidebar (`SidebarModel`), or a card of the Space manager
 * (`SpaceBoardCardSidebar`), which draws the same page for its own Space.
 */
export interface SidebarPageOwner {
    /** The sidebar's elements, renames, selection and modifiers the page's rows read. */
    readonly owner: WindowSidebar;
    /** The menus the page's rows open. */
    readonly menus: SidebarMenus;
    /** The presses, lift and row motion of the page's rows. */
    readonly input: SidebarInput;
    /** The utility lists an open one of which takes the page, or null where none opens. */
    readonly utilities: UtilityPresentation | null;
    /** Whether the Library heads its list with its search, where the page has no address field above it. */
    readonly libraryHeadsWithSearch: boolean;
    /** Whether the page offers a new tab, which a card of the Space manager leaves out (Mac `opensNewTabs`). */
    readonly opensNewTabs: boolean;
    /** Where the window's layout stands the Space's own pieces, or null for a page that keeps them in their usual order. */
    readonly layout: SidebarPageLayout | null;
    /** Whether the page names its saved tabs under a caption, as the practice does, instead of the Space's header. */
    readonly captionsSavedTabs: boolean;
    readonly newTabLabel: string;
    readonly savedCaption: string;
    readonly privateSpaceLabel: string;
    readonly spaceActionsLabel: string;
    readonly extensionPageKey: string;

    /** The page of `space`, the live one or one passing in a slide. */
    pageView(space: SpaceState, isLive: boolean): SidebarPageView;
    /** The sidebar a tab row's trailing controls act through, where the page offers them. */
    rowSidebar(view: SidebarPageView): SidebarModel | undefined;
    openNewTab(): void;
    folderHasTabsToClose(view: SidebarPageView, folder: FolderState): boolean;
    pressFolder(folderId: string, renaming: boolean, event: PointerEvent & { currentTarget: HTMLElement }): void;
    toggleFolder(folder: FolderState, event: MouseEvent | KeyboardEvent): void;
    closeFolderTabs(view: SidebarPageView, folder: FolderState): void;
    folderContextMenu(folderId: string, event: MouseEvent): void;
    residesWithoutPage(tabId: string): boolean;
    activatesRow(event: MouseEvent | KeyboardEvent): boolean;
    pressTab(tabId: string, renaming: boolean, event: PointerEvent & { currentTarget: HTMLElement }): void;
    activateTab(tabId: string, event: MouseEvent | KeyboardEvent): void;
    showTab(tabId: string): void;
    tabContextMenu(tabId: string, event: MouseEvent): void;
    tabLoading(pageId: string | null): boolean;
    pinnedDescription(loaded: boolean, pageId: string | null, tabId: string): string;
    pressPinnedKey(event: KeyboardEvent): void;
    returnToSavedLocation(tabId: string, event: MouseEvent): boolean;
    pinnedAuxClick(tab: TabState, event: MouseEvent): void;
    tileTitle(tab: TabState): string | undefined;
    toggleSavedTabs(space: SpaceState): void;
    spaceActions(anchor: HTMLElement): void;
    backgroundContextMenu(event: MouseEvent): void;
    doubleClickBackground(event: MouseEvent): void;
}

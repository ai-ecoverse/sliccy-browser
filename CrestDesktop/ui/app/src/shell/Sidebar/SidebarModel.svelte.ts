import { untrack } from "svelte";

import {
    type BrandColor,
    BrowserCommand,
    ChooseTabIcon,
    ExpandSavedTabs,
    FolderMenuChoice,
    type FolderState,
    type LayoutEdgePlacement,
    PagePhase,
    type PageState,
    SetFolderColor,
    SetFolderSymbol,
    SidebarChromeLabel,
    type SpaceState,
    TabIconMode,
    TabMenuAction,
    TabMenuChoice,
    TabPlacement,
    type TabState,
    TextFormat,
} from "@crest/contracts";
import { motion } from "@crest/design";

import { EmojiIcon } from "../../appearance/EmojiIcon";
import { SpecialKey } from "../../core/SpecialKey";
import { residentNativeTabs } from "../../native-tabs";
import type { Session } from "../../Session";
import { SpaceAccess } from "../../spaces/SpaceAccess";
import { UtilityPresentation } from "../../utilities/UtilityPresentation.svelte";
import { FolderArtworkModel } from "../FolderArtworkModel.svelte";
import type { LayoutPieces } from "../Layout/LayoutPieces.svelte";
import { PreviewState } from "../PreviewState.svelte";
import { TabStatusPresentation } from "../TabStatus/TabStatusPresentation.svelte";
import { WindowCommands } from "../WindowCommands";
import { FolderClosing } from "./FolderClosing";
import { SidebarInput } from "./SidebarInput.svelte";
import { SidebarItem } from "./SidebarItem";
import type { Lift } from "./SidebarLift.svelte";
import type { SidebarMenus } from "./SidebarMenus";
import type { SidebarPageLayout, SidebarPageOwner } from "./SidebarPageOwner";
import { type SidebarPageHost, SidebarPageView } from "./SidebarPageView";
import { SidebarTabControlsModel } from "./SidebarTabControlsModel.svelte";
import type { PracticeSidebar, WindowSidebar } from "./WindowSidebar.svelte";

/** Reactive inputs supplied to the window or practice sidebar. */
export interface SidebarSource {
    readonly space: SpaceState;
    readonly spaces: readonly SpaceState[];
    readonly shownTabId: string | null;
    readonly shownTabs: ReadonlyMap<string, string>;
    readonly page: PageState | null;
    readonly pagesByTab: ReadonlyMap<string, string>;
    readonly practice: PracticeSidebar | undefined;
    /** The pieces of the window's layout, or null in the practice, which has none. */
    readonly pieces: LayoutPieces | null;
    /** The pieces the sidebar's side of the window's layout holds, or null in the practice and across a bar. */
    readonly side: LayoutEdgePlacement | null;
    /** Whether the Library opens as a sidebar of its own, leaving these tabs in view. */
    readonly libraryStandsAlone: boolean;
    /** Whether the Library's search heads its list, rather than taking the address field's place. */
    readonly libraryHeadsWithSearch: boolean;
    readonly previewsEnabled: boolean;
}

/**
 * Coordinates the sidebar's cached Space projection, drag lift, selection
 * presentation, utility lists, folder/tab look pickers, and preview layer
 * interactions.
 */
export class SidebarModel implements SidebarPageHost, SidebarPageOwner {
    // #region Variables

    private readonly session: Session;
    private readonly source: SidebarSource;
    private readonly text: TextFormat;

    /** The window sidebar owner holding elements, selection, rename, and look state. */
    public readonly owner: WindowSidebar;

    /** The sidebar context menus presenter. */
    public readonly menus: SidebarMenus;

    /** The sidebar's pointer, drag-lift, selection, and row-motion controller. */
    public readonly input: SidebarInput;

    /** The core's trailing and middle-click actions in this sidebar. */
    public readonly tabControls: SidebarTabControlsModel;

    /** The window's Library, or null in the practice sidebar. */
    public readonly utilities: UtilityPresentation | null;

    /** The window's sidebar and the practice's both offer a new tab. */
    public readonly opensNewTabs = true;

    /** Where the window's layout stands the Space's own pieces, or null in the practice, which keeps their usual order. */
    public get layout(): SidebarPageLayout | null {
        const { pieces, side } = this.source;
        return pieces && { pieces, side };
    }

    public get libraryHeadsWithSearch(): boolean {
        return this.source.libraryHeadsWithSearch;
    }

    /** Whether the Library is open in place of the tabs. */
    private get libraryCoversTabs(): boolean {
        return Boolean(this.utilities?.surface) && !this.source.libraryStandsAlone;
    }

    /** Whether the page names its saved tabs under a caption, as the practice does. */
    public get captionsSavedTabs(): boolean {
        return Boolean(this.source.practice);
    }

    /** The active Space id, memoized so core updates within the same Space keep an active rename open. */
    private readonly spaceId = $derived.by(() => this.source.space.id);

    /** The tabs in the active Space, indexed by id. */
    public readonly tabs = $derived.by(() => new Map(this.source.space.tabs.map((tab) => [tab.id, tab])));

    /** The folders in the active Space, indexed by id. */
    public readonly folders = $derived.by(
        () => new Map(this.source.space.folders.map((folder) => [folder.id, folder])),
    );

    /** Whether the active Space is currently locked. */
    public readonly shownLocked = $derived.by(() => {
        this.session.coreVersion;
        return SpaceAccess.shared.isLocked(this.session.core, this.source.space);
    });

    /** The set of tab ids currently resident (engine page, native view, or practice tab). */
    private readonly residents = $derived.by(() => {
        this.session.coreVersion;
        return new Set([
            ...this.source.pagesByTab.keys(),
            ...residentNativeTabs,
            ...(this.source.practice ? this.source.space.tabs.map((tab) => tab.id) : []),
        ]);
    });

    /** The cached visible sidebar outline projection for the active Space. */
    public readonly projection = $derived.by(() =>
        this.owner.visibility.project(
            this.source.space,
            this.source.shownTabId,
            this.residents,
            Boolean(this.source.practice) || !this.showsTitle || this.source.space.settings.isSavedTabsExpanded,
        ),
    );

    /** Whether the Space's title, which folds its saved tabs away, stands over them. */
    private get showsTitle(): boolean {
        return this.source.pieces?.layout.described?.showsSpaceTitle ?? true;
    }

    /** The active drag lift state, or null while idle. */
    public get lift(): Lift | null {
        return this.input.drag.current;
    }

    /** The folder whose color or icon picker is currently open, or null. */
    public readonly lookedFolder = $derived.by(() =>
        this.owner.folderLook ? (this.folders.get(this.owner.folderLook.folderId) ?? null) : null,
    );

    /** The tab whose icon picker is currently open, or null. */
    public readonly lookedTab = $derived.by(() =>
        this.owner.tabLook ? (this.tabs.get(this.owner.tabLook.tabId) ?? null) : null,
    );

    /** The active tab in the shown Space, for the address bar. */
    public get shownTab(): TabState | undefined {
        return this.tabs.get(this.source.shownTabId ?? "");
    }

    /** Whether hover tab previews are active now. */
    public get previewsActive(): boolean {
        return (
            this.source.previewsEnabled &&
            !this.shownLocked &&
            !this.lift &&
            !this.owner.isRenaming &&
            !this.libraryCoversTabs
        );
    }

    /** The page key handed to `PinnedExtensionStrip` to react to URL or title changes. */
    public get extensionPageKey(): string {
        return `${this.source.page?.live.url ?? ""}|${this.source.page?.live.title ?? ""}`;
    }

    /** The label for the New Tab row. */
    public get newTabLabel(): string {
        return BrowserCommand.newTab.title;
    }

    /** The heading over saved tabs in the practice sidebar. */
    public get savedCaption(): string {
        return TabPlacement.saved.title;
    }

    /** The accessible label for the private-Space lock icon. */
    public get privateSpaceLabel(): string {
        return SidebarChromeLabel.privateSpace.text;
    }

    /** The tooltip and accessible label for the Space Actions button. */
    public get spaceActionsLabel(): string {
        return SidebarChromeLabel.spaceActions.text;
    }

    /** The title and accessible label for the folder or group color picker. */
    public get folderColorLabel(): string {
        return this.lookedFolder?.isGroup ? SidebarChromeLabel.groupColor.text : SidebarChromeLabel.folderColor.text;
    }

    /** The title and accessible label for the folder icon picker. */
    public get folderIconLabel(): string {
        return SidebarChromeLabel.folderIcon.text;
    }

    /** The current emoji of `lookedFolder`, or null. */
    public get lookedFolderEmoji(): string | null {
        return this.lookedFolder ? EmojiIcon.emojiOf(this.lookedFolder.displaySymbol) : null;
    }

    /** The reset button title for the folder icon picker when a custom icon is set. */
    public get folderIconResetLabel(): string | null {
        if (!this.lookedFolder) return null;
        return FolderArtworkModel.isDefaultSymbol(this.lookedFolder.displaySymbol)
            ? null
            : SidebarChromeLabel.useFolderIcon.text;
    }

    /** The title and accessible label for the tab icon picker. */
    public get tabIconLabel(): string {
        return SidebarChromeLabel.tabIcon.text;
    }

    /** The current emoji of `lookedTab`, or null. */
    public get lookedTabEmoji(): string | null {
        return this.lookedTab ? EmojiIcon.emojiOf(this.lookedTab.symbol) : null;
    }

    /** The reset button title for the tab icon picker when a custom icon is set. */
    public get tabIconResetLabel(): string | null {
        if (!this.lookedTab) return null;
        return this.lookedTab.iconMode.followsPage ? null : SidebarChromeLabel.useWebsiteIcon.text;
    }

    /** The tab carried by the active drag lift when lifting a tab, if any. */
    public get liftedTab(): TabState | undefined {
        const lift = this.lift;
        return lift && !lift.item.kind.opensList ? this.tabs.get(lift.item.id) : undefined;
    }

    /** The folder carried by the active drag lift when lifting a folder, if any. */
    public get liftedFolder(): FolderState | undefined {
        const lift = this.lift;
        return lift && lift.item.kind.opensList ? this.folders.get(lift.item.id) : undefined;
    }

    /** The page id of the lifted tab, or null. */
    public get liftedPageId(): string | null {
        const lift = this.lift;
        return lift && !lift.item.kind.opensList ? (this.source.pagesByTab.get(lift.item.id) ?? null) : null;
    }

    // #endregion

    // #region Constructors

    /** Creates the sidebar model and wires window element, presentation, pruning, and rename effects. */
    public constructor(
        session: Session,
        owner: WindowSidebar,
        menus: SidebarMenus,
        utilityPresentation: UtilityPresentation | undefined,
        source: SidebarSource,
    ) {
        this.session = session;
        this.owner = owner;
        this.menus = menus;
        this.source = source;
        this.text = TextFormat.shared;
        this.input = new SidebarInput(session, owner, menus);
        this.tabControls = new SidebarTabControlsModel(session, source, menus.presenter);
        this.utilities = source.practice ? null : (utilityPresentation ?? new UtilityPresentation(session));

        $effect.pre(() => {
            const id = this.spaceId;
            const visible = this.projection;
            const selectable = !this.shownLocked && !this.libraryCoversTabs;
            untrack(() => this.owner.present(id, visible, selectable));
        });

        $effect.pre(() => {
            this.owner.hasRoomForFields = !this.source.side?.form.isRail;
        });

        $effect(() => {
            const visibleSpaces = this.source.spaces;
            untrack(() => this.owner.visibility.prune(visibleSpaces));
        });

        $effect(() => {
            const id = this.spaceId;
            untrack(() => this.owner.showsSpace(id));
        });
    }

    // #endregion

    // #region Actions - Page Views

    /** Builds the view snapshot for `pageSpace` (reusing cached derived state when `isLive`). */
    public pageView(pageSpace: SpaceState, isLive: boolean): SidebarPageView {
        const pageTabs = isLive ? this.tabs : new Map(pageSpace.tabs.map((tab) => [tab.id, tab]));
        const pageFolders = isLive ? this.folders : new Map(pageSpace.folders.map((folder) => [folder.id, folder]));
        const pageShownTabId = isLive ? this.source.shownTabId : (this.source.shownTabs.get(pageSpace.id) ?? null);
        const pageLift = isLive ? this.lift : null;
        // The practice always shows its saved tabs, as the Mac's does.
        const savedTabsExpanded = Boolean(this.source.practice) || pageSpace.settings.isSavedTabsExpanded;
        const rows = isLive
            ? this.projection
            : this.owner.visibility.project(pageSpace, pageShownTabId, this.residents, savedTabsExpanded);
        const cards = this.session.state.windows
            .get(this.session.windowId)
            ?.cards.find((candidate) => candidate.spaceId === pageSpace.id);
        const canClearAll = isLive && !this.shownLocked && (rows.current?.tabCount ?? 0) > 0;
        const canClearOthers = isLive && !this.shownLocked && (cards?.canClearOthers ?? canClearAll);
        const locked = isLive
            ? this.shownLocked
            : (this.session.coreVersion, SpaceAccess.shared.isLocked(this.session.core, pageSpace));
        return new SidebarPageView(
            this,
            pageSpace,
            pageTabs,
            pageFolders,
            pageShownTabId,
            rows,
            isLive,
            cards,
            pageLift,
            isLive ? this.owner.renamedTab : null,
            isLive ? this.owner.renamedFolder : null,
            this.input.shaken,
            savedTabsExpanded,
            canClearAll,
            canClearOthers,
            this.libraryCoversTabs,
            locked,
        );
    }

    /** The live page's rows take the window's tab controls; a page passing in a slide has none. */
    public rowSidebar(view: SidebarPageView): SidebarModel | undefined {
        return view.live ? this : undefined;
    }

    /** Whether `tabId` is resident without an engine page (native view or practice tab). */
    public residesWithoutPage(tabId: string): boolean {
        this.session.coreVersion;
        return Boolean(this.source.practice) || residentNativeTabs.has(tabId);
    }

    /** Whether `tabId` is resident or backed by a live engine page. */
    public isTabLoaded(tabId: string): boolean {
        if (this.residesWithoutPage(tabId)) return true;
        const pageId = this.source.pagesByTab.get(tabId) ?? null;
        return pageId !== null && this.session.state.pages.get(pageId)?.phase === PagePhase.live;
    }

    /** Whether `item` is marked selected in the active Space. */
    public isMarked(item: string): boolean {
        return this.owner.marked(item, this.tabs, this.folders);
    }

    /** Whether `item` is currently held in the sidebar selection. */
    public isHeld(item: string): boolean {
        return this.owner.selection.contains(item);
    }

    /** Whether assistive technology hears `item` as selected. */
    public isAnnouncedSelected(item: string, isShown: boolean): boolean {
        return this.owner.selection.announcesSelected(item, isShown);
    }

    /** Whether the active drag lift takes the row out of its list. */
    public isLifted(rowId: string): boolean {
        return this.input.drag.hides(rowId);
    }

    /** Whether the active drag lift aims at the given insertion gap. */
    public isGapAt(section: TabPlacement, folderId: string | null, beforeRow: string | null): boolean {
        const gap = this.lift?.gap;
        return gap?.section === section && gap.folderId === folderId && gap.beforeRowId === beforeRow;
    }

    /** Formats the accessible label for a Space's saved-tabs disclosure button. */
    public savedTabsAriaLabel(space: SpaceState): string {
        return this.text.format(SidebarChromeLabel.savedTabsLabel.text, [space.settings.name]);
    }

    /** Returns the accessible description for a Space's saved-tabs disclosure button. */
    public savedTabsDescription(expanded: boolean): string {
        return expanded ? SidebarChromeLabel.collapsesSavedTabs.text : SidebarChromeLabel.expandsSavedTabs.text;
    }

    /** Tooltip title for a pinned tile, omitted when hover tab previews are enabled. */
    public tileTitle(tab: TabState): string | undefined {
        return this.session.appearance.current.previewsTabsOnHover ? undefined : tab.displayTitle;
    }

    // #endregion

    // #region Actions - Interaction

    /** Toggles the saved-tabs expansion state for `pageSpace`. */
    public toggleSavedTabs(pageSpace: SpaceState): void {
        this.input.motion.prepare();
        void this.session.core.send(
            ExpandSavedTabs({
                workspaceId: this.session.workspaceId,
                spaceId: pageSpace.id,
                isExpanded: !pageSpace.settings.isSavedTabsExpanded,
            }),
        );
    }

    /** Opens a new tab in the practice window or through the window command palette. */
    public openNewTab(): void {
        if (this.source.practice) {
            this.source.practice.openExampleTab();
            return;
        }
        WindowCommands.of(this.session)?.palette.openNewTab();
    }

    /** Handles pointer down on a folder row when not currently renaming it. */
    public pressFolder(
        folderId: string,
        renaming: boolean,
        event: PointerEvent & { currentTarget: HTMLElement },
    ): void {
        if (!renaming) this.input.press(SidebarItem.folder(folderId), event);
    }

    /** Selects and toggles a folder row when an activation click/key fires. */
    public toggleFolder(folder: FolderState, event: MouseEvent | KeyboardEvent): void {
        if (!this.input.activates(event)) return;
        this.owner.selectFolder(folder.id);
        this.input.toggleFolder(folder);
    }

    /** Opens the context menu for a folder row. */
    public folderContextMenu(folderId: string, event: MouseEvent): void {
        this.menus.folder(event, this.source.space.id, folderId);
    }

    /** Whether `folder`'s header offers its close-all button: it holds tabs that button would close. */
    public folderHasTabsToClose(view: SidebarPageView, folder: FolderState): boolean {
        if (!view.live) return false;
        const tabIds = view.rows.folderMembers.get(folder.id) ?? [];
        return FolderClosing.of(folder).hasTabsToClose(tabIds, (tabId) => this.isTabLoaded(tabId));
    }

    /**
     * Closes what `folder` holds to close, as the Mac's
     * `BrowserFolderGroup.closeAllTabs`: the core's folder action unloads a
     * saved folder's loaded tabs, and the folder folds away, or archives a
     * group's or open folder's tabs, which takes the folder along. That one
     * stays unfolded, so Undo brings it back as it stood.
     */
    public closeFolderTabs(view: SidebarPageView, folder: FolderState): void {
        if (!this.folderHasTabsToClose(view, folder)) return;
        if (folder.location.isDurable && view.rows.expanded.has(folder.id)) this.input.toggleFolder(folder);
        this.menus.presenter.choose(
            FolderMenuChoice({
                workspaceId: this.session.workspaceId,
                spaceId: this.source.space.id,
                folderId: folder.id,
                action: FolderClosing.of(folder).action,
            }),
        );
    }

    /** Handles pointer down on a tab row when not currently renaming it. */
    public pressTab(tabId: string, renaming: boolean, event: PointerEvent & { currentTarget: HTMLElement }): void {
        if (!renaming) this.input.press(SidebarItem.tab(tabId), event);
    }

    /** Whether a row gesture activates its tab. */
    public activatesRow(event: MouseEvent | KeyboardEvent): boolean {
        return this.input.activates(event);
    }

    /** Activates a tab row when the input allows activation. */
    public activateTab(tabId: string, event: MouseEvent | KeyboardEvent): void {
        if (this.input.activates(event)) this.input.activate(tabId);
    }

    /** Shows the tab in this sidebar's Space, as a status badge's action asks. */
    public showTab(tabId: string): void {
        this.input.activate(tabId);
    }

    /** Activates a tile when the option itself has the keyboard. */
    public pressPinnedKey(event: KeyboardEvent): void {
        if (event.target !== event.currentTarget) return;
        if (!SpecialKey.returnKey.matches(event) && !SpecialKey.space.matches(event)) return;
        if (event.ctrlKey || event.altKey || event.metaKey || event.shiftKey) return;
        event.preventDefault();
        if (event.currentTarget instanceof HTMLElement) event.currentTarget.click();
    }

    /** Whether the tab's page is loading. */
    public tabLoading(pageId: string | null): boolean {
        return pageId !== null && this.session.state.pages.get(pageId)?.live.isLoading === true;
    }

    /** The tile's state is spoken separately from the page title. */
    public pinnedDescription(loaded: boolean, pageId: string | null, tabId: string): string {
        return TabStatusPresentation.pinnedDescription(this.session, pageId, loaded, this.source.space.id, tabId);
    }

    /** Returns a tab to its saved URL and shows it, as BrowserSavedLocationRestoreAction does on the Mac. */
    public returnToSavedLocation(tabId: string, event: MouseEvent): boolean {
        if (!this.input.activates(event) || this.shownLocked || !this.tabs.get(tabId)?.isAwayFromSavedAddress)
            return false;
        this.menus.presenter.choose(
            TabMenuChoice({
                workspaceId: this.session.workspaceId,
                spaceId: this.source.space.id,
                tabId,
                action: TabMenuAction.returnToSavedUrl,
                isNativeResident: residentNativeTabs.has(tabId),
            }),
        );
        this.input.activate(tabId);
        return true;
    }

    /** Handles auxiliary click on a pinned tile. */
    public pinnedAuxClick(tab: TabState, event: MouseEvent): void {
        if (event.button === 1) this.tabControls.middleClick(tab.id);
    }

    /** Opens the context menu for a tab row or pinned tile. */
    public tabContextMenu(tabId: string, event: MouseEvent): void {
        this.menus.tab(event, this.source.space.id, tabId);
    }

    /** Opens the Space header's actions for the Space the window shows. */
    public spaceActions(anchor: HTMLElement): void {
        this.menus.spaceActions(anchor, this.source.space.id);
    }

    /** Opens the sidebar background context menu outside the practice window. */
    public backgroundContextMenu(event: MouseEvent): void {
        if (!this.source.practice) this.menus.background(event, this.source.space.id);
    }

    /** Opens a new tab when double-clicking empty space in the tab list. */
    public doubleClickBackground(event: MouseEvent): void {
        if (event.target === event.currentTarget) this.openNewTab();
    }

    /** Selects a tab from the hover preview layer when the Space is unlocked. */
    public selectPreviewTab(tabId: string): void {
        if (!this.shownLocked) this.input.activate(tabId);
    }

    /** Begins a drag press from a folder preview card when the tab row is not mounted in the outline. */
    public pressPreviewRow(tabId: string, event: PointerEvent & { currentTarget: HTMLElement }): void {
        const item = SidebarItem.tab(tabId);
        if (!this.owner.elements.row(item)) this.input.press(item, event);
    }

    /** Activates a tab from a folder preview card and dismisses the preview. */
    public activatePreviewRow(tabId: string, event: MouseEvent | KeyboardEvent): void {
        if (this.shownLocked || !this.input.activates(event)) return;
        PreviewState.shared.dismiss();
        this.input.activate(tabId);
    }

    /** Opens the tab context menu from a folder preview card and dismisses the preview. */
    public previewRowContextMenu(tabId: string, event: MouseEvent): void {
        PreviewState.shared.dismiss();
        this.menus.tab(event, this.source.space.id, tabId);
    }

    // #endregion

    // #region Actions - Appearance Pickers

    /** Applies a color to the currently targeted folder. */
    public chooseFolderColor(color: BrandColor): void {
        const folder = this.lookedFolder;
        if (!folder) return;
        this.sendLook(
            SetFolderColor({
                workspaceId: this.session.workspaceId,
                spaceId: this.source.space.id,
                folderId: folder.id,
                color,
            }),
        );
    }

    /** Applies an emoji icon to the currently targeted folder and closes the picker. */
    public chooseFolderEmoji(emoji: string): void {
        const folder = this.lookedFolder;
        if (!folder) return;
        this.sendLook(
            SetFolderSymbol({
                workspaceId: this.session.workspaceId,
                spaceId: this.source.space.id,
                folderId: folder.id,
                symbol: `crest.emoji:${emoji}`,
            }),
        );
        this.owner.closeFolderLook();
    }

    /** Restores the default folder icon and closes the picker. */
    public resetFolderIcon(): void {
        const folder = this.lookedFolder;
        if (!folder) return;
        this.sendLook(
            SetFolderSymbol({
                workspaceId: this.session.workspaceId,
                spaceId: this.source.space.id,
                folderId: folder.id,
                symbol: "folder",
            }),
        );
        this.owner.closeFolderLook();
    }

    /** Applies a custom emoji icon to the currently targeted tab and closes the picker. */
    public chooseTabEmoji(emoji: string): void {
        const tab = this.lookedTab;
        if (!tab) return;
        this.chooseTabLook(tab, TabIconMode.emoji, emoji);
    }

    /** Restores the website favicon on the currently targeted tab and closes the picker. */
    public resetTabIcon(): void {
        const tab = this.lookedTab;
        if (!tab) return;
        this.chooseTabLook(tab, TabIconMode.automatic, null);
    }

    private sendLook(intent: Parameters<Session["core"]["send"]>[0]): void {
        void this.session.core.send(intent).catch(() => {});
    }

    private chooseTabLook(tab: TabState, mode: TabIconMode, emoji: string | null): void {
        this.sendLook(
            ChooseTabIcon({
                workspaceId: this.session.workspaceId,
                spaceId: this.source.space.id,
                tabId: tab.id,
                mode,
                emoji,
                accent: null,
            }),
        );
        this.owner.closeTabLook();
    }

    // #endregion
}

import {
    type AppPreferencesChanged,
    AppPreferencesStatics,
    type ArchiveChanged,
    type ArchivedTabState,
    type AuthenticationAsked,
    type BarLayoutChanged,
    type Change,
    type ChangePerformer,
    type DataDeleted,
    type DeviceAppearanceChanged,
    type DeviceLayoutChanged,
    type DownloadApprovalAsked,
    type DownloadDestinationAsked,
    type DownloadPreferencesChanged,
    type DownloadsRemoved,
    type DownloadUpdated,
    type EnginesChanged,
    type ExtensionInstallAsked,
    type ExtensionInstallChanged,
    type FilterListsChanged,
    type FoldersChanged,
    type FolderState,
    type HistoryChanged,
    type HistoryEntryState,
    type InstalledExtensionsChanged,
    type LinkPreferencesChanged,
    type OfferedWindowAdopted,
    type PageChanged,
    type PageOpened,
    type PagePreferencesChanged,
    type PageRemoved,
    performChange,
    type PermissionAsked,
    type PlatformActionRequested,
    type PromptSettled,
    type ScriptDialogAsked,
    type SearchCatalogChanged,
    type SetupCompletedChanged,
    type SetupDraftChanged,
    type SetupFinished,
    type SetupFlowChanged,
    type SharedPinsChanged,
    type ShortcutsChanged,
    type SidebarChanged,
    type SidebarList,
    type SiteContentBlockingChanged,
    type SiteControlExtensionOrderChanged,
    type SitePermissionsChanged,
    type SiteZoomChanged,
    type SpaceAvailabilityChanged,
    type SpaceGroupsChanged,
    type SpaceLockChanged,
    type SpacesChanged,
    type SpaceSettingsChanged,
    type SplitGroupsChanged,
    type SplitGroupState,
    type TabFaviconAssigned,
    type TabsChanged,
    type TabState,
    type TransientPageClosed,
    type TransientPageIconFound,
    type TransientPagePromoted,
    type WebsiteDataRead,
    type WindowChanged,
    type WindowClosed,
    type WorkspaceChanged,
    type WorkspaceClosed,
    type WorkspaceOpened,
} from "@crest/contracts";

import type { CoreState } from "./CoreState";

// #region Types

interface ChangeApplication {
    updatesReadModel: boolean;
}

// #endregion

/**
 * Applies each core `Change` to its owning `CoreState` read model. Every
 * member of `Change` is implemented as a method so new contract changes are
 * enforced at compile time.
 */
export class CoreStateChanges implements ChangePerformer<ChangeApplication> {
    // #region Variables

    private readonly state: CoreState;

    // #endregion

    // #region Constructors

    /** Creates an applier that mutates `state`'s read-model collections in place. */
    public constructor(state: CoreState) {
        this.state = state;
    }

    // #endregion

    // #region Actions - Applying

    /** Applies the batch in order and answers whether it updated the read model. */
    public applyBatch(changes: readonly Change[]): boolean {
        const application = { updatesReadModel: true };
        let updated = false;
        for (let index = 0; index < changes.length; index++) {
            const change = changes[index];
            if (change === undefined) continue;
            application.updatesReadModel = true;
            performChange(change, this, application);
            updated ||= application.updatesReadModel;
        }
        return updated;
    }

    /**
     * A collection after a change that names what it updated and removed, and
     * maybe a new order. An updated item keeps its place; a new one goes last, or
     * every updated one goes first, in the change's order, where the collection
     * `prepends` as a history does.
     */
    private reconcile<T>(
        current: readonly T[],
        updated: readonly T[],
        removed: readonly string[],
        order: readonly string[] | null,
        idOf: (item: T) => string = (item: T): string => (item as { readonly id: string }).id,
        prepends = false,
    ): T[] {
        const incoming = new Map(updated.map((item) => [idOf(item), item]));
        const gone = new Set(removed);
        if (prepends && !order) {
            for (const id of incoming.keys()) gone.add(id);
            return [...incoming.values(), ...current.filter((item) => !gone.has(idOf(item)))];
        }
        const kept: T[] = [];
        for (const item of current) {
            const id = idOf(item);
            const replacement = incoming.get(id);
            if (replacement) incoming.delete(id);
            if (replacement || !gone.has(id)) kept.push(replacement ?? item);
        }
        const placed = [...kept, ...incoming.values()];
        // A history entry retitled in its place names an order its rows already stand in.
        if (!order || (placed.length === order.length && placed.every((item, index) => idOf(item) === order[index])))
            return placed;
        const byId = new Map(placed.map((item) => [idOf(item), item]));
        return order.flatMap((id) => byId.get(id) ?? []);
    }

    // #endregion

    // #region Actions - Workspaces and Spaces

    /** Records an opened workspace session. */
    public workspaceOpened(change: WorkspaceOpened): void {
        this.state.openSession(change.workspaceId, change.kind, change.session);
    }

    /** Removes a closed workspace from the read model. */
    public workspaceClosed(change: WorkspaceClosed): void {
        this.state.workspaces.delete(change.workspaceId);
    }

    /** Updates a workspace's default Space and in-flight Space deletions. */
    public workspaceChanged(change: WorkspaceChanged): void {
        const workspace = this.state.workspaces.get(change.workspaceId);
        if (workspace) {
            this.state.workspaces.set(change.workspaceId, {
                ...workspace,
                defaultSpaceId: change.defaultSpaceId,
                spaceDeletions: change.spaceDeletions,
            });
        }
    }

    /** Records the groups a workspace's Spaces now form. */
    public spaceGroupsChanged(change: SpaceGroupsChanged): void {
        const workspace = this.state.workspaces.get(change.workspaceId);
        if (workspace) this.state.workspaces.set(change.workspaceId, { ...workspace, spaceGroups: change.groups });
    }

    /**
     * Removes the `removed` Spaces and places each `added` Space, whole, after
     * the Spaces that stay, unless the change names the order. A Space named in
     * both arrives again whole and leaves its old place.
     */
    public spacesChanged(change: SpacesChanged): void {
        const workspace = this.state.workspaces.get(change.workspaceId);
        if (!workspace) return;
        const spaces = new Map(workspace.spaces);
        for (const id of change.removed) spaces.delete(id);
        for (const space of change.added) spaces.set(space.id, space);
        const arriving = change.added.map((space) => space.id);
        const leaving = new Set([...change.removed, ...arriving]);
        const staying = workspace.order.filter((id) => !leaving.has(id));
        const order = (change.order ?? [...staying, ...arriving]).filter((id) => spaces.has(id));
        this.state.workspaces.set(change.workspaceId, { ...workspace, spaces, order });
    }

    /** Replaces a Space's settings snapshot. */
    public spaceSettingsChanged(change: SpaceSettingsChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            settings: change.settings,
        }));
    }

    /** Takes whether this process may not show a Space, and whether this device is deleting it. */
    public spaceAvailabilityChanged(change: SpaceAvailabilityChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            isLocked: change.isLocked,
            isDeleting: change.isDeleting,
        }));
    }

    /** Takes the sidebar view the core composed for a Space that shares pins. */
    public sharedPinsChanged(change: SharedPinsChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            sharedPins: change.sharedPins,
        }));
    }

    /** Reconciles a Space's tabs against updated, removed, and reordered entries. */
    public tabsChanged(change: TabsChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            tabs: this.reconcile<TabState>(space.tabs, change.updated, change.removed, change.order),
        }));
    }

    /** Reconciles a Space's folders against updated, removed, and reordered entries. */
    public foldersChanged(change: FoldersChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            folders: this.reconcile<FolderState>(space.folders, change.updated, change.removed, change.order),
        }));
    }

    /**
     * Replaces each updated sidebar list (section top level or folder inside),
     * drops lists belonging to removed folders, and leaves every other list untouched.
     * A folder has one inside, whichever section it is in, so one that moves
     * between sections replaces the inside it had.
     */
    public sidebarChanged(change: SidebarChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => {
            const key = (list: SidebarList): string =>
                list.folderId ? `folder:${list.folderId}` : `section:${list.section.name}`;
            const removed = new Set(change.removedFolderIds);
            const incoming = new Map(change.lists.map((list) => [key(list), list]));
            const lists = space.sidebar.lists
                .filter((list) => !(list.folderId && removed.has(list.folderId)))
                .map((list) => incoming.get(key(list)) ?? list);
            const kept = new Set(lists.map(key));
            for (const list of change.lists) if (!kept.has(key(list))) lists.push(list);
            return { ...space, sidebar: { lists } };
        });
    }

    /** Replaces a Space's split groups. */
    public splitGroupsChanged(change: SplitGroupsChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            splitGroups: change.groups as readonly SplitGroupState[],
        }));
    }

    /** Reconciles a Space's archived tabs, replacing entries in place or appending new ones. */
    public archiveChanged(change: ArchiveChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            archivedTabs: this.reconcile<ArchivedTabState>(
                space.archivedTabs,
                change.archived,
                change.removed,
                change.order,
                (entry) => entry.tab.id,
            ),
        }));
    }

    /** Reconciles a Space's history, placing newly recorded entries first. */
    public historyChanged(change: HistoryChanged): void {
        this.state.replaceSpace(change.workspaceId, change.spaceId, (space) => ({
            ...space,
            history: this.reconcile<HistoryEntryState>(
                space.history,
                change.recorded,
                change.removed,
                change.order,
                undefined,
                true,
            ),
        }));
    }

    /** Records a Space's latest lock and authentication status. */
    public spaceLockChanged(change: SpaceLockChanged): void {
        this.state.spaceAccess.set(change.spaceId, change);
    }

    // #endregion

    // #region Actions - Windows and Pages

    /** Replaces a window's state snapshot. */
    public windowChanged(change: WindowChanged): void {
        this.state.windows.set(change.window.id, change.window);
    }

    /** Removes a closed window from the read model. */
    public windowClosed(change: WindowClosed): void {
        this.state.windows.delete(change.windowId);
    }

    /** Records a newly opened page. */
    public pageOpened(change: PageOpened): void {
        this.state.pages.set(change.page.id, change.page);
    }

    public pagePreferencesChanged(change: PagePreferencesChanged): void {
        this.state.pagePreferences = change.preferences;
    }

    public siteZoomChanged(_change: SiteZoomChanged): void {
        this.state.siteZoomRevision++;
    }

    /** Replaces a page's state snapshot. */
    public pageChanged(change: PageChanged): void {
        this.state.pages.set(change.page.id, change.page);
        if (change.page.tabId !== null) this.state.adoptedWindows.delete(change.page.id);
    }

    /** Removes a closed page from the read model. */
    public pageRemoved(change: PageRemoved): void {
        this.state.pages.delete(change.pageId);
        this.state.adoptedWindows.delete(change.pageId);
        this.state.closedTransientPages.delete(change.pageId);
        this.state.pageIcons.delete(change.pageId);
        this.state.promotedTransientPages.delete(change.pageId);
    }

    /** Records that the engine holds an icon, or a sharper one, for a transient page. */
    public transientPageIconFound(change: TransientPageIconFound): void {
        this.countIcon(change.pageId);
    }

    /** Records that a tab takes the icon its page's engine now holds, which may be another one for the same address. */
    public tabFaviconAssigned(change: TabFaviconAssigned): void {
        if (change.adopts && change.pageId !== null) this.countIcon(change.pageId);
    }

    private countIcon(pageId: string): void {
        this.state.pageIcons.set(pageId, (this.state.pageIcons.get(pageId) ?? 0) + 1);
    }

    /** Records a transient page closed by its page or engine. */
    public transientPageClosed(change: TransientPageClosed): void {
        this.state.closedTransientPages.add(change.pageId);
    }

    /** Records a popup adoption or updates it with the frame that took the page. */
    public offeredWindowAdopted(change: OfferedWindowAdopted): void {
        this.state.adoptedWindows.set(change.pageId, change);
    }

    /** Records a transient page promoted to a tab. */
    public transientPagePromoted(change: TransientPagePromoted): void {
        this.state.promotedTransientPages.set(change.pageId, change);
    }

    /** Queues a window platform action to run once the current batch finishes applying. */
    public platformActionRequested(change: PlatformActionRequested, application: ChangeApplication): void {
        application.updatesReadModel = false;
        this.state.platformActions.request(change);
    }

    // #endregion

    // #region Actions - Prompts and Downloads

    /** Records a pending JavaScript dialog prompt. */
    public scriptDialogAsked(change: ScriptDialogAsked): void {
        this.state.prompts.set(change.promptId, change);
    }

    /** Records a pending HTTP authentication prompt. */
    public authenticationAsked(change: AuthenticationAsked): void {
        this.state.prompts.set(change.promptId, change);
    }

    /** Records a pending site permission prompt. */
    public permissionAsked(change: PermissionAsked): void {
        this.state.prompts.set(change.promptId, change);
    }

    /** Clears a settled page or download prompt. */
    public promptSettled(change: PromptSettled): void {
        this.state.prompts.delete(change.promptId);
        this.state.downloadApprovalPrompts.delete(change.promptId);
        this.state.downloadDestinationPrompts.delete(change.promptId);
    }

    /** Inserts or replaces a download in the core's ordered list, and keeps what its row shows. */
    public downloadUpdated(change: DownloadUpdated): void {
        const updated = change.row.download;
        const index = this.state.downloads.findIndex((download) => download.id === updated.id);
        const downloads = [...this.state.downloads];
        if (index >= 0) downloads[index] = updated;
        else downloads.splice(Math.min(Math.max(change.position, 0), downloads.length), 0, updated);
        this.state.downloads = downloads;
        this.state.downloadRows.set(updated.id, change.row);
    }

    /** Removes finished or cleared downloads by identifier. */
    public downloadsRemoved(change: DownloadsRemoved): void {
        const removed = new Set(change.downloadIds);
        this.state.downloads = this.state.downloads.filter((download) => !removed.has(download.id));
        for (const id of removed) this.state.downloadRows.delete(id);
    }

    /** Records a pending risky-download approval prompt. */
    public downloadApprovalAsked(change: DownloadApprovalAsked): void {
        this.state.downloadApprovalPrompts.set(change.promptId, change);
    }

    /** Records a pending download destination prompt. */
    public downloadDestinationAsked(change: DownloadDestinationAsked): void {
        this.state.downloadDestinationPrompts.set(change.promptId, change);
    }

    // #endregion

    // #region Actions - Preferences, Privacy and Extensions

    /** Replaces the registered engine roster. */
    public enginesChanged(change: EnginesChanged): void {
        this.state.engines = change.roster;
    }

    /** Replaces the device's keyboard shortcuts snapshot. */
    public shortcutsChanged(change: ShortcutsChanged): void {
        this.state.shortcuts = change;
    }

    /** Replaces the search catalog and Space defaults snapshot. */
    public searchCatalogChanged(change: SearchCatalogChanged): void {
        this.state.search = change;
    }

    /** Replaces a Space's saved site permissions and advances the permission revision. */
    public sitePermissionsChanged(change: SitePermissionsChanged): void {
        this.state.sitePermissionRevision++;
        this.state.sitePermissions.set(change.spaceId, change.records);
    }

    /** Records the completion of a website-data deletion request. */
    public dataDeleted(change: DataDeleted): void {
        this.state.endDeletion(change.requestId, change.deleted);
    }

    /** Stores the sites found by a website-data read request. */
    public websiteDataRead(change: WebsiteDataRead): void {
        this.state.websiteDataReads.set(change.requestId, change);
    }

    /** Updates a workspace's app preferences, falling back to defaults when unset. */
    public appPreferencesChanged(change: AppPreferencesChanged): void {
        const workspace = this.state.workspaces.get(change.workspaceId);
        if (workspace) {
            this.state.workspaces.set(change.workspaceId, {
                ...workspace,
                appPreferences: change.preferences ?? AppPreferencesStatics.default,
            });
        }
    }

    /** Records a pending extension install prompt. */
    public extensionInstallAsked(change: ExtensionInstallAsked): void {
        this.state.extensionPrompts.set(change.promptId, change);
    }

    /** Records an extension install's stage and clears its prompts once ended. */
    public extensionInstallChanged(change: ExtensionInstallChanged): void {
        this.state.extensionInstalls.set(change.install.installId, change.install);
        // An install that ended asks nothing more.
        if (change.install.stage.hasEnded) {
            for (const [promptId, asked] of this.state.extensionPrompts) {
                if (asked.installId === change.install.installId) this.state.extensionPrompts.delete(promptId);
            }
        }
    }

    /** Replaces the ad-blocking filter lists snapshot. */
    public filterListsChanged(change: FilterListsChanged): void {
        this.state.filterLists = change.lists;
    }

    /** Replaces the installed extensions list for a profile. */
    public installedExtensionsChanged(change: InstalledExtensionsChanged): void {
        this.state.installedExtensions.set(change.profileId, change.extensions);
    }

    /** Replaces the device's link opening preferences. */
    public linkPreferencesChanged(change: LinkPreferencesChanged): void {
        this.state.links = change.preferences;
    }

    /** Replaces where each Space's downloads go. */
    public downloadPreferencesChanged(change: DownloadPreferencesChanged): void {
        this.state.downloadPreferences = change.spaces;
    }

    /** Replaces the device's appearance preferences. */
    public deviceAppearanceChanged(change: DeviceAppearanceChanged): void {
        this.state.appearance = change.appearance;
    }

    /** The bar of iPhone and iPad, which the desktop shell does not draw. */
    public barLayoutChanged(_change: BarLayoutChanged, application: ChangeApplication): void {
        application.updatesReadModel = false;
    }

    /** Replaces the window layout of this device, and what its history holds. */
    public deviceLayoutChanged(change: DeviceLayoutChanged): void {
        this.state.deviceLayout = change.layout;
        this.state.layoutHistory = change.history;
    }

    /** Replaces the list of sites with ad blocking turned off. */
    public siteContentBlockingChanged(change: SiteContentBlockingChanged): void {
        this.state.blockingSites = change.sites;
    }

    /** Replaces the order of extensions among Site Controls' tiles. */
    public siteControlExtensionOrderChanged(change: SiteControlExtensionOrderChanged): void {
        this.state.siteControlExtensionOrder = change.order;
    }

    // #endregion

    // #region Actions - Setup

    /** Records whether this device has completed first-run setup. */
    public setupCompletedChanged(change: SetupCompletedChanged): void {
        this.state.setupCompleted = change.completed;
    }

    /** Replaces the in-progress setup draft. */
    public setupDraftChanged(change: SetupDraftChanged): void {
        this.state.setupDraft = change.draft;
    }

    /** Records the finished setup event and its Getting Started Space. */
    public setupFinished(change: SetupFinished): void {
        this.state.setupFinished = change;
    }

    /** Replaces the active setup flow state. */
    public setupFlowChanged(change: SetupFlowChanged): void {
        this.state.setupFlow = change.flow;
    }

    // #endregion

    // #region Actions - Unread

    /** Changes read only by prompts, unbuilt desktop features, or platform services. */
    public agentPreferencesChanged(): void {}
    public agentSessionsChanged(): void {}
    public closePageAsked(): void {}
    public closeReady(): void {}
    public cloudArrivalsTaken(): void {}
    public cloudMergeBegan(): void {}
    public cloudSyncAdvanced(): void {}
    public cloudTransportChanged(): void {}
    public contentRuleListsChanged(): void {}
    public downloadStarted(): void {}
    public elementsUnblocked(): void {}
    public enginePreferencesChanged(): void {}
    /** The window still keeps its pages' media sessions itself. */
    public mediaSessionsChanged(): void {}
    public navigationRecorded(): void {}
    /** The Mac says once that an extension handles passwords; the desktop interface does not say it. */
    public noticeDue(): void {}
    public offeredPageAdopted(): void {}
    public pageRehosted(): void {}
    public pageUnloaded(): void {}
    /** Windows has no other engine to offer, so this never arrives there. */
    public protectedMediaOffered(): void {}
    /** The window hears this through `CoreState.subscribe` and posts a notice for its shown page. */
    public protectedMediaUnplayable(): void {}
    public quitWithDownloadsAsked(): void {}
    /** The Mac opens What's New on crestbrowser.com; Windows has no release page yet. */
    public releaseNotesDue(): void {}
    public saved(): void {}
    public sessionAdopted(): void {}
    /** The Windows interface does not offer Site Control top actions yet. */
    public siteControlTopActionsChanged(): void {}
    public spaceDeletionBegan(): void {}
    public storageFailed(): void {}
    public syncJournalChanged(): void {}
    public syncRecordsSkipped(): void {}
    public syncStagingFailed(): void {}
    public tabCopied(): void {}
    public tabPagePutAway(): void {}
    /** Windows never hears it: its core releases closed tabs' pages itself. */
    public tabPagesDismissed(): void {}
    public tabSavedImageChanged(): void {}
    public tabsImported(): void {}
    /** Tab reveal events hold no read-model state on Windows yet. */
    public tabsOpened(): void {}
    public windowBroughtForward(): void {}
    public windowRecordsAdopted(): void {}

    // #endregion
}

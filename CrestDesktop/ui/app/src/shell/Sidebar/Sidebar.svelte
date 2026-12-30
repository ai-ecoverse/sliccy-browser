<script lang="ts" module>
    import type { PageState, SpaceState } from "@crest/contracts";

    import type { Downloads } from "../../Downloads.svelte";
    import type { Session } from "../../Session";
    import type { TabPictures } from "../../switcher/TabPictures";
    import type { UtilityPresentation as WindowUtilities } from "../../utilities/UtilityPresentation.svelte";
    import type { LayoutPieces } from "../Layout/LayoutPieces.svelte";
    import type { SidebarMenus as WindowSidebarMenus } from "./SidebarMenus";
    import type { PracticeSidebar, WindowSidebar } from "./WindowSidebar.svelte";

    interface SidebarProps {
        readonly previews?: { pictures: TabPictures; enabled: boolean };
        readonly session: Session;
        readonly space: SpaceState;
        readonly spaces: readonly SpaceState[];
        readonly shownTabId: string | null;
        /** The tab the window shows in each Space, which a Space's page marks as a slide shows it. */
        readonly shownTabs: ReadonlyMap<string, string>;
        readonly page: PageState | null;
        /** Each tab's live page in this window, by tab. */
        readonly pagesByTab: ReadonlyMap<string, string>;
        /** The window's downloads, inside Crest's own window; none in development. */
        readonly downloads: Downloads | null;
        /** The window's sidebar as the rest of the window reaches it, or the practice window's own. */
        readonly windowSidebar: WindowSidebar;
        /** The sidebar's menus, which the core answers, under the window the sidebar stands in. */
        readonly sidebarMenus: WindowSidebarMenus;
        /** The window's utility lists; the practice's sidebar opens none. */
        readonly utilityPresentation?: WindowUtilities;
        /** What the window's layout stands in the sidebar round the Space's own pieces; the practice has none. */
        readonly pieces?: LayoutPieces;
        /** Whether the Space's tabs stand side by side across a bar, rather than down a side. */
        readonly isAcross?: boolean;
        /** The Getting Started practice this sidebar serves, if it is the practice's rather than the window's. */
        readonly practice?: PracticeSidebar;
    }
</script>

<script lang="ts">
    import { untrack } from "svelte";

    import { SidebarChromeLabel } from "@crest/contracts";

    import SpacePageStrip from "../../spaces/SpacePageStrip.svelte";
    import LibraryCornerLayer from "../../utilities/Library/LibraryCornerLayer.svelte";
    import { LayoutItems } from "../Layout/LayoutItems";
    import LayoutSideLinesView from "../Layout/LayoutSideLinesView.svelte";
    import LayoutSideTitle from "../Layout/LayoutSideTitle.svelte";
    import { ColorPicker, EmojiPicker, Popover } from "../pickers";
    import TabPreviewLayer from "../TabPreview.svelte";
    import LiftPreview from "./LiftPreview.svelte";
    import { SidebarModel } from "./SidebarModel.svelte";
    import SidebarSpacePage from "./SidebarSpacePage.svelte";
    import { SidebarWindowDrag } from "./SidebarWindowDrag";
    import TabRow from "./TabRow.svelte";

    /**
     * The window's sidebar: navigation, the address field, the Space's pinned
     * tiles, its organized and open tabs, and the Space switcher. Rows come from
     * the core's sidebar outline, which already orders and nests them.
     */
    let {
        session,
        space,
        spaces,
        shownTabId,
        shownTabs,
        page,
        pagesByTab,
        downloads,
        windowSidebar,
        sidebarMenus,
        utilityPresentation,
        pieces,
        isAcross = false,
        practice,
        previews,
    }: SidebarProps = $props();

    const side = $derived(isAcross ? null : (pieces?.layout.side ?? null));
    const outlineId = $props.id();
    /** Moves the window from the tabs' empty room: always in a strip, and in a sidebar while the title bar hides. */
    const windowDrag = new SidebarWindowDrag({
        get shell() {
            return isAcross || pieces?.layout.titleBarHides ? session.shell : null;
        },
    });
    const scrollPositions = new Map<string, number>();
    const model = new SidebarModel(
        untrack(() => session),
        untrack(() => windowSidebar),
        untrack(() => sidebarMenus),
        untrack(() => utilityPresentation),
        {
            get space() {
                return space;
            },
            get spaces() {
                return spaces;
            },
            get shownTabId() {
                return shownTabId;
            },
            get shownTabs() {
                return shownTabs;
            },
            get page() {
                return page;
            },
            get pagesByTab() {
                return pagesByTab;
            },
            get pieces() {
                return pieces ?? null;
            },
            get side() {
                return side;
            },
            get libraryStandsAlone() {
                return pieces?.libraryStandsAlone ?? false;
            },
            get libraryHeadsWithSearch() {
                return (pieces?.layout.placement?.librarySearch ?? null) === null;
            },
            get practice() {
                return practice;
            },
            get previewsEnabled() {
                return previews?.enabled ?? false;
            },
        },
    );
    /** The row along the window's top, which moves the window. */
    const titleRow = $derived(side && LayoutItems.titleRow(side));
</script>

<!-- One Space's page of the sidebar, as the Mac's BrowserSidebarSpacePage: its pins, its header and its tabs. -->
{#snippet renderPage(pageSpace: SpaceState, isLive: boolean)}
    <SidebarSpacePage
        {session}
        host={model}
        space={pageSpace}
        live={isLive}
        {pagesByTab}
        {page}
        {downloads}
        {scrollPositions}
        {outlineId}
        {windowDrag}
    />
{/snippet}

<aside
    bind:this={model.owner.element}
    aria-label={SidebarChromeLabel.tabs.text}
    tabindex="-1"
    class={["sidebar", practice && "practice-sidebar", isAcross && "across", side?.form.isRail && "rail"]}
    style:--sidebar-corner-radius="{session.appearance.current.cornerRadius}px"
    style:--sidebar-drop-room={model.lift && `${model.lift.room}px`}
>
    {#if practice}
        <!-- The practice has one Space, and no Space strip to slide. -->
        <div class="space-pages"><div class="space-page">{@render renderPage(space, true)}</div></div>
    {/if}
    {#if pieces && side}
        <LayoutSideLinesView items={titleRow ? side.parts.head.slice(1) : side.parts.head} {side} {pieces} />
    {/if}

    {#if !practice}
        <SpacePageStrip
            {spaces}
            liveId={space.id}
            paints={session.paints}
            gestureArea={model.owner.element}
            render={renderPage}
        />
    {/if}

    {#if pieces && side}
        <LayoutSideLinesView items={side.parts.foot} {side} {pieces} />
        {#if pieces.sidebarHoldsLibrary}<LibraryCornerLayer corner={pieces.corner} />{/if}
        <LayoutSideTitle {side} {pieces} />
    {/if}
    {#if model.owner.folderLook?.choosesColor && model.lookedFolder}
        <Popover
            anchor={model.owner.folderLook.anchor}
            label={model.folderColorLabel}
            onClose={() => model.owner.closeFolderLook()}
        >
            <ColorPicker
                title={model.folderColorLabel}
                color={model.lookedFolder.displayColor}
                resetTitle={null}
                onChoose={(color) => model.chooseFolderColor(color)}
                onReset={() => model.owner.closeFolderLook()}
            />
        </Popover>
    {/if}
    {#if model.owner.folderLook && !model.owner.folderLook.choosesColor && model.lookedFolder}
        <Popover
            anchor={model.owner.folderLook.anchor}
            label={model.folderIconLabel}
            onClose={() => model.owner.closeFolderLook()}
        >
            <EmojiPicker
                title={model.folderIconLabel}
                current={model.lookedFolderEmoji}
                resetTitle={model.folderIconResetLabel}
                onChoose={(emoji) => model.chooseFolderEmoji(emoji)}
                onReset={() => model.resetFolderIcon()}
            />
        </Popover>
    {/if}
    {#if model.owner.tabLook && model.lookedTab}
        <!-- The Mac's BrowserIconCustomizationPresentation for a tab. -->
        <Popover
            anchor={model.owner.tabLook.anchor}
            label={model.tabIconLabel}
            onClose={() => model.owner.closeTabLook()}
        >
            <EmojiPicker
                title={model.tabIconLabel}
                current={model.lookedTabEmoji}
                resetTitle={model.tabIconResetLabel}
                onChoose={(emoji) => model.chooseTabEmoji(emoji)}
                onReset={() => model.resetTabIcon()}
            />
        </Popover>
    {/if}
    {#if model.lift}
        <LiftPreview
            {session}
            drag={model.input.drag}
            lift={model.lift}
            tab={model.liftedTab}
            folder={model.liftedFolder}
            pageId={model.liftedPageId}
        />
    {/if}
</aside>

{#if previews}
    <TabPreviewLayer
        {session}
        {space}
        tabs={model.tabs}
        {shownTabId}
        folderMembers={model.projection.folderMembers}
        {pagesByTab}
        pictures={previews.pictures}
        enabled={model.previewsActive}
        onSelect={(id) => model.selectPreviewTab(id)}
    >
        {#snippet folderRow(tab, inner)}
            <TabRow
                {session}
                sidebar={model}
                {tab}
                preview={inner}
                pageId={pagesByTab.get(tab.id) ?? null}
                resident={model.residesWithoutPage(tab.id)}
                depth={0}
                inSplit={false}
                selected={tab.id === shownTabId}
                renaming={false}
                rowId={null}
                marked={false}
                held={false}
                announcedSelected={tab.id === shownTabId}
                lifted={false}
                insertsBefore={false}
                drop={null}
                onPress={(event) => model.pressPreviewRow(tab.id, event)}
                canActivate={(event) => model.activatesRow(event)}
                onSelect={(event) => model.activatePreviewRow(tab.id, event)}
                spaceId={space.id}
                onShowPeek={() => model.selectPreviewTab(tab.id)}
                onContextMenu={(event) => model.previewRowContextMenu(tab.id, event)}
                onRenamed={(title) => model.owner.finishRename(title)}
            />
        {/snippet}
    </TabPreviewLayer>
{/if}

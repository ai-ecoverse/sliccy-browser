<script lang="ts" module>
    import type { PageState, SpaceState } from "@crest/contracts";

    import type { Browsing } from "../../core/Browsing";
    import type { Downloads } from "../../Downloads.svelte";
    import type { Session } from "../../Session";
    import type { TabPictures } from "../../switcher/TabPictures";
    import type { UtilityPresentation as WindowUtilities } from "../../utilities/UtilityPresentation.svelte";
    import type { SidebarMenus as WindowSidebarMenus } from "./SidebarMenus";
    import type { PracticeSidebar, WindowSidebar } from "./WindowSidebar.svelte";

    interface SidebarProps {
        readonly previews?: { pictures: TabPictures; enabled: boolean };
        readonly session: Session;
        readonly browsing: Browsing;
        readonly space: SpaceState;
        readonly spaces: readonly SpaceState[];
        readonly shownTabId: string | null;
        /** The tab the window shows in each Space, which a Space's page marks as a slide shows it. */
        readonly shownTabs: ReadonlyMap<string, string>;
        readonly page: PageState | null;
        /** Each tab's live page in this window, by tab. */
        readonly pagesByTab: ReadonlyMap<string, string>;
        /** Whether the navigation buttons head the sidebar, as on the Mac, rather than the window's title bar. */
        readonly showsNavigation: boolean;
        readonly addressInSidebar?: boolean;
        /** The window's downloads, inside Crest's own window; none in development. */
        readonly downloads: Downloads | null;
        /** The window's sidebar as the rest of the window reaches it, or the practice window's own. */
        readonly windowSidebar: WindowSidebar;
        /** The sidebar's menus, which the core answers, under the window the sidebar stands in. */
        readonly sidebarMenus: WindowSidebarMenus;
        /** The window's utility lists; the practice's sidebar opens none. */
        readonly utilityPresentation?: WindowUtilities;
        /** Whether the sidebar is docked beside the page rather than floating over it. */
        readonly docked: boolean;
        /** Floats a docked sidebar over the page, or docks a floating one. */
        readonly onToggleDock: () => void;
        /** The Getting Started practice this sidebar serves, if it is the practice's rather than the window's. */
        readonly practice?: PracticeSidebar;
    }
</script>

<script lang="ts">
    import { untrack } from "svelte";

    import { SidebarChromeLabel } from "@crest/contracts";

    import { Presence } from "../../animation/Presence";
    import SpacePageStrip from "../../spaces/SpacePageStrip.svelte";
    import SpaceSwitcher from "../../spaces/SpaceSwitcher.svelte";
    import LibraryButton from "../../utilities/Library/LibraryButton.svelte";
    import LibraryCornerLayer from "../../utilities/Library/LibraryCornerLayer.svelte";
    import { LibraryCornerState } from "../../utilities/Library/LibraryCornerState.svelte";
    import LibrarySearch from "../../utilities/Library/LibrarySearch.svelte";
    import { ChromeBarTransition } from "../ChromeBarTransition";
    import ChromeButton from "../ChromeButton.svelte";
    import NavigationButtons from "../NavigationButtons.svelte";
    import { ColorPicker, EmojiPicker, Popover } from "../pickers";
    import SidebarWidgets from "../SidebarWidgets/SidebarWidgets.svelte";
    import TabPreviewLayer from "../TabPreview.svelte";
    import LiftPreview from "./LiftPreview.svelte";
    import PageAddress from "./PageAddress.svelte";
    import { SidebarModel } from "./SidebarModel.svelte";
    import SidebarSpacePage from "./SidebarSpacePage.svelte";
    import TabRow from "./TabRow.svelte";

    /**
     * The window's sidebar: navigation, the address field, the Space's pinned
     * tiles, its organized and open tabs, and the Space switcher. Rows come from
     * the core's sidebar outline, which already orders and nests them.
     */
    let {
        session,
        browsing,
        space,
        spaces,
        shownTabId,
        shownTabs,
        page,
        pagesByTab,
        addressInSidebar = true,
        showsNavigation,
        downloads,
        windowSidebar,
        sidebarMenus,
        utilityPresentation,
        docked,
        onToggleDock,
        practice,
        previews,
    }: SidebarProps = $props();

    const outlineId = $props.id();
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
            get docked() {
                return docked;
            },
            get practice() {
                return practice;
            },
            get previewsEnabled() {
                return previews?.enabled ?? false;
            },
        },
    );
    const corner =
        model.utilities &&
        new LibraryCornerState(
            untrack(() => session),
            model.utilities,
            model.menus.presenter,
            {
                get downloads() {
                    return downloads;
                },
            },
        );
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
    />
{/snippet}

<aside
    bind:this={model.owner.element}
    aria-label={SidebarChromeLabel.tabs.text}
    tabindex="-1"
    class={`sidebar${practice ? " practice-sidebar" : ""}`}
    style:--sidebar-corner-radius="{session.appearance.current.cornerRadius}px"
    style:--sidebar-drop-room={model.lift && `${model.lift.room}px`}
>
    {#if practice}
        <!-- The practice has one Space, and no Space strip to slide. -->
        <div class="space-pages"><div class="space-page">{@render renderPage(space, true)}</div></div>
    {/if}
    {#if !practice && showsNavigation}
        <div class="sidebar-toolbar" transition:ChromeBarTransition.sidebar={session.appearance.current.sidebarOnRight}>
            <span class="window-drag"></span>
            <NavigationButtons {browsing} menus={model.menus.presenter} windowId={session.windowId} {page} />
        </div>
    {/if}
    {#if !practice && addressInSidebar}
        <div
            class="address-area address-stack"
            transition:ChromeBarTransition.sidebar={session.appearance.current.sidebarOnRight}
        >
            <!-- The Library's search takes the address field's place, as tall as it, so the pages under it
             keep their place while they slide, as the Mac's sidebar chrome swaps them. -->
            {#if model.utilities?.surface}
                <div class="address-layer" transition:Presence.transition={model.addressSwap}>
                    <LibrarySearch presentation={model.utilities} {space} />
                </div>
            {:else}
                <div class="address-layer" transition:Presence.transition={model.addressSwap}>
                    <PageAddress
                        {session}
                        menus={model.menus.presenter}
                        {browsing}
                        {space}
                        worn={model.wornSpace}
                        {page}
                        tab={model.shownTab}
                    />
                </div>
            {/if}
        </div>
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

    {#if model.utilities && corner}
        {@const utilities = model.utilities}
        <SidebarWidgets {session} />
        <!-- The Library button keeps to the switcher's corner at the window's edge, as the Mac's outer
         corner does, and the dock toggle to the page side. -->
        {#snippet libraryButton()}
            <LibraryButton presentation={utilities} menus={model.menus.presenter} {corner} />
        {/snippet}
        {#snippet dockButton()}
            <ChromeButton symbol={model.dockButtonSymbol} label={model.dockButtonLabel} onClick={onToggleDock} />
        {/snippet}
        <SpaceSwitcher
            {spaces}
            selectedId={space.id}
            appearance={session.appearance}
            paints={session.paints}
            onSelect={(spaceId) => model.selectSpace(spaceId)}
            onReorder={(spaceIds) => model.reorderSpaces(spaceIds)}
            onCrestMenu={(spaceId, event) => model.spaceCrestContextMenu(spaceId, event)}
            leading={session.appearance.current.sidebarOnRight ? dockButton : libraryButton}
            trailing={session.appearance.current.sidebarOnRight ? libraryButton : dockButton}
        />
        <LibraryCornerLayer {corner} />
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
                row={null}
                marked={false}
                held={false}
                announcedSelected={tab.id === shownTabId}
                lifted={false}
                insertsBefore={false}
                aimedAround={false}
                onPress={(event) => model.pressPreviewRow(tab.id, event)}
                canActivate={(event) => model.activatesRow(event)}
                onSelect={(event) => model.activatePreviewRow(tab.id, event)}
                onContextMenu={(event) => model.previewRowContextMenu(tab.id, event)}
                onRenamed={(title) => model.owner.finishRename(title)}
            />
        {/snippet}
    </TabPreviewLayer>
{/if}

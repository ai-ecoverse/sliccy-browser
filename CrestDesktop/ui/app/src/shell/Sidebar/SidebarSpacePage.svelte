<script lang="ts" module>
    import type { PageState, SpaceState } from "@crest/contracts";

    import type { Downloads } from "../../Downloads.svelte";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import type { SidebarPageOwner } from "./SidebarPageOwner";
    import type { SidebarWindowDrag } from "./SidebarWindowDrag";

    interface SidebarSpacePageProps {
        readonly session: Session;
        /** What the page reads and acts through: the window's sidebar, or a card of the Space manager. */
        readonly host: SidebarPageOwner;
        readonly space: SpaceState;
        /** Whether this is the page the window shows, rather than one passing in a slide. */
        readonly live: boolean;
        /** Each tab's live page in this window, by tab. */
        readonly pagesByTab: ReadonlyMap<string, string>;
        /** The page the window shows, which the pinned extensions act on. */
        readonly page: PageState | null;
        /** The window's downloads, inside Crest's own window; none in development. */
        readonly downloads: Downloads | null;
        /** Where each Space's list was scrolled to, kept from one showing to the next. */
        readonly scrollPositions: Map<string, number>;
        /** The prefix of the outline's branch ids, unique to the sidebar or card. */
        readonly outlineId: string;
        /** Moves the window from the list's empty room; the Space manager's cards have none. */
        readonly windowDrag?: SidebarWindowDrag;
    }
</script>

<script lang="ts">
    import {
        BrowserCommand,
        LayoutForm,
        type LayoutPiece,
        MenuLabel,
        type SidebarList,
        TabPlacement,
    } from "@crest/contracts";

    import { BrandColorStyle } from "../../appearance/BrandColorStyle";
    import { Portal } from "../../Portal";
    import { SpaceIdentityIcon } from "../../spaces/SpaceIdentity";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import LibraryPane from "../../utilities/Library/LibraryPane.svelte";
    import LibrarySlide from "../../utilities/Library/LibrarySlide.svelte";
    import ChromeButton from "../ChromeButton.svelte";
    import { ChromeButtonPress } from "../ChromeButtonPress";
    import { PinnedExtensionStrip } from "../ExtensionActions";
    import LayoutSideLinesView from "../Layout/LayoutSideLinesView.svelte";
    import { PreviewState } from "../PreviewState.svelte";
    import { RovingFocus } from "../RovingFocus";
    import SidebarScrollAffordance from "../SidebarScrollAffordance.svelte";
    import { SidebarScrollAffordanceModel } from "../SidebarScrollAffordanceModel.svelte";
    import SplitGroupHeader from "../SplitGroupHeader.svelte";
    import CurrentTabsDivider from "./CurrentTabsDivider.svelte";
    import FolderRow from "./FolderRow.svelte";
    import PinDropPlace from "./PinDropPlace.svelte";
    import PinnedGrid from "./PinnedGrid.svelte";
    import PinnedTileFace from "./PinnedTileFace.svelte";
    import { SidebarItem } from "./SidebarItem";
    import { SidebarPageView } from "./SidebarPageView";
    import { SidebarRowMotion } from "./SidebarRowMotion.svelte";
    import { SidebarSpaceParts } from "./SidebarSpaceParts";
    import TabDropParts from "./TabDropParts.svelte";
    import TabRow from "./TabRow.svelte";

    /**
     * One Space's page of the sidebar, as the Mac's BrowserSidebarSpacePage:
     * its pins, its header and its tabs, for the window's sidebar or for a
     * card of the Space manager, which draws the same page for its Space.
     */
    let {
        session,
        host,
        space,
        live,
        pagesByTab,
        page,
        downloads,
        scrollPositions,
        outlineId,
        windowDrag,
    }: SidebarSpacePageProps = $props();

    const layout = $derived(host.layout);
    /** Whether the tabs stand without the Space's title over them. */
    const hidesTitle = $derived(layout?.pieces.layout.described?.showsSpaceTitle === false);
    const view = $derived(host.pageView(space, live));
    /** Whether the window's keys act on this Space, and not on another it shows. */
    const keysActHere = $derived(
        host.owner.keysActHere && session.state.windows.get(session.windowId)?.shownSpaceId === space.id,
    );
</script>

{#snippet newTabRow()}
    {#if host.opensNewTabs}
        <button
            class="sidebar-row new-tab-row"
            onclick={() => host.openNewTab()}
            {@attach CommandTooltip.of(() => ({ command: BrowserCommand.newTab, showsKeys: keysActHere }))}
        >
            <span class="row-glyph"><SymbolIcon name="plus" /></span>
            <span class="row-title">{host.newTabLabel}</span>
        </button>
    {/if}
{/snippet}
{#snippet clearLine()}
    <CurrentTabsDivider
        modifiers={host.owner.modifiers}
        canClearAll={view.canClearAll}
        canClearOthers={view.canClearOthers}
        sidebar={host.owner}
        spaceId={space.id}
        {keysActHere}
    />
{/snippet}
{#snippet renderList(list: SidebarList, branch?: string)}
    {@const current = SidebarPageView.isCurrentTop(list)}
    <section
        class={`tab-section${SidebarPageView.isCurrentTop(list) ? " current-tabs" : ""}${view.gapAt(list.section, list.folderId, null) ? " drop-at-end" : ""}`}
        data-list-section={list.section.name}
        data-list-folder={list.folderId ?? ""}
    >
        {#if SidebarPageView.isCurrentTop(list)}
            {@render clearLine()}
            {@render newTabRow()}
        {/if}
        <div
            class="sidebar-outline"
            role={branch ? "group" : "tree"}
            id={branch}
            data-branch={branch}
            aria-label={branch ? undefined : current ? MenuLabel.currentTabs.text : MenuLabel.savedTabs.text}
            aria-multiselectable={branch ? undefined : true}
            {@attach branch ? undefined : RovingFocus.tree.attach()}
        >
            {#each list.rows as row (row.id)}
                {@const insertsBefore = view.gapAt(list.section, list.folderId, row.id)}
                {#if row.kind.opensList}
                    {@const folder = view.folders.get(row.id)}
                    {#if folder}
                        {@const renamesFolder = view.renamedFolder === folder.id}
                        {@const inside = view.rows.insides.get(folder.id)}
                        {@const branch = inside && outlineId + "-folder-" + folder.id}
                        <div
                            class={["folder-section", folder.isGroup && "group", view.isLifted(folder.id) && "lifted"]}
                            style={SidebarRowMotion.sectionPlacement(row.depth)}
                            style:--folder-tint={BrandColorStyle.css(folder.displayColor)}
                        >
                            <FolderRow
                                {folder}
                                {branch}
                                tabCount={view.rows.folderCounts.get(folder.id) ?? 0}
                                hasTabsToClose={host.folderHasTabsToClose(view, folder)}
                                expanded={view.rows.expanded.has(folder.id)}
                                elements={host.owner.elements}
                                depth={row.depth}
                                renaming={renamesFolder}
                                marked={view.marked(SidebarItem.folder(folder.id))}
                                held={view.held(SidebarItem.folder(folder.id))}
                                {insertsBefore}
                                aimedInto={view.lift?.state?.targetedFolderId === folder.id}
                                onPress={(event) => host.pressFolder(folder.id, renamesFolder, event)}
                                onToggle={(event) => host.toggleFolder(folder, event)}
                                onCloseTabs={() => host.closeFolderTabs(view, folder)}
                                onOpenActions={(anchor) => host.menus.folderActions(anchor, space.id, folder.id)}
                                onContextMenu={(event) => host.folderContextMenu(folder.id, event)}
                                onRenamed={(title) => host.owner.finishRename(title)}
                            />
                            {#if inside}
                                {@render renderList(inside, branch)}
                            {/if}
                        </div>
                    {/if}
                {:else}
                    {@const split = view.splitRow(row)}
                    {#snippet tabRows()}
                        {#each split.listed as tab (tab.id)}
                            {@const renamesTab = view.renamedTab === tab.id}
                            <TabRow
                                {session}
                                sidebar={host.rowSidebar(view)}
                                {tab}
                                pageId={pagesByTab.get(tab.id) ?? null}
                                resident={host.residesWithoutPage(tab.id)}
                                depth={row.kind.groupsTabs ? row.depth + 1 : row.depth}
                                inSplit={row.kind.groupsTabs}
                                selected={tab.id === view.shownTabId}
                                renaming={renamesTab}
                                rowId={row.kind.groupsTabs ? null : row.id}
                                marked={!row.kind.groupsTabs && view.marked(SidebarItem.tab(tab.id))}
                                held={view.held(SidebarItem.tab(tab.id))}
                                announcedSelected={view.announcedSelected(
                                    SidebarItem.tab(tab.id),
                                    tab.id === view.shownTabId,
                                )}
                                lifted={view.isLifted(tab.id)}
                                elements={host.owner.elements}
                                insertsBefore={insertsBefore && !row.kind.groupsTabs}
                                drop={view.dropOn(tab.id)}
                                canActivate={(event) => host.activatesRow(event)}
                                onPress={(event) => host.pressTab(tab.id, renamesTab, event)}
                                onSelect={(event) => host.activateTab(tab.id, event)}
                                spaceId={space.id}
                                onShowPeek={() => host.showTab(tab.id)}
                                onContextMenu={(event) => host.tabContextMenu(tab.id, event)}
                                onRenamed={(title) => host.owner.finishRename(title)}
                            />
                        {/each}
                    {/snippet}
                    {#if row.kind.groupsTabs}
                        {@const branch = outlineId + "-split-" + row.id}
                        {@const drop = view.dropOn(row.id)}
                        <div
                            class={`split-card${split.splitMarked ? " unit-selected" : ""}${insertsBefore ? " drop-before" : ""}${view.isLifted(row.id) ? " lifted" : ""}`}
                            data-row={row.id}
                            data-before-tab={row.members[0]}
                            data-members={row.members.join(" ")}
                        >
                            {#if split.groupId}
                                <!-- Where the window's selection holds a member, the menu is the selection's. -->
                                <SplitGroupHeader
                                    {session}
                                    {space}
                                    groupId={split.groupId}
                                    {branch}
                                    group={split.group}
                                    members={split.memberTabs}
                                    focusedId={split.focusedMember}
                                    focusedDeck={view.cards?.splitGroupId === split.groupId
                                        ? view.cards.focusedDeck
                                        : null}
                                    {pagesByTab}
                                    depth={row.depth}
                                    sidebar={host.owner}
                                    menus={host.menus}
                                    motion={host.input.motion}
                                />
                            {/if}
                            <div class="sidebar-outline" role="group" id={branch} data-branch={branch}>
                                {@render tabRows()}
                            </div>
                            {#if drop}
                                <TabDropParts {drop} />
                            {/if}
                        </div>
                    {:else}
                        {@render tabRows()}
                    {/if}
                {/if}
            {/each}
        </div>
    </section>
{/snippet}
{#snippet pinnedExtensions()}
    <div class="sidebar-pinned-band">
        <PinnedExtensionStrip
            {session}
            menus={host.menus.presenter}
            {space}
            pageId={page?.id ?? null}
            pageKey={host.extensionPageKey}
            live={view.live}
        />
    </div>
{/snippet}
{#snippet pinnedTabs(apart?: LayoutForm)}
    {#if view.showsPins}
        {@const takesFirst = apart && view.pinnedCount === 0}
        <PinnedGrid
            appearance={session.appearance}
            className="pinned-grid"
            count={view.pinSlotCount}
            data-list-section={TabPlacement.pinned.name}
            data-list-folder=""
        >
            {#each view.pinnedTabs as tab (tab.id)}
                {#if view.gapAt(TabPlacement.pinned, null, tab.id)}
                    <div
                        class="pin-gap"
                        aria-hidden="true"
                        {@attach (element) => host.input.drag.measurePinGap(element)}
                    ></div>
                {/if}
                {@const pageId = pagesByTab.get(tab.id) ?? null}
                {@const loaded = view.isTabLoaded(tab.id)}
                <!-- The card says what the tile is, where the person keeps previews. -->
                <div
                    role="option"
                    tabindex="-1"
                    class={`pinned-tile${tab.id === view.shownTabId ? " selected" : ""}${loaded ? "" : " unloaded"}${view.marked(SidebarItem.tab(tab.id)) ? " unit-selected" : ""}${view.shaken.has(tab.id) ? " shaken" : ""}${view.isLifted(tab.id) ? " lifted" : ""}`}
                    data-row={tab.id}
                    data-motion-tab={tab.id}
                    data-before-tab={tab.id}
                    {@attach host.owner.elements.mount(SidebarItem.tab(tab.id))}
                    aria-label={tab.displayTitle}
                    aria-busy={host.tabLoading(pageId) || undefined}
                    {...{ "aria-description": host.pinnedDescription(loaded, pageId, tab.id) }}
                    aria-current={tab.id === view.shownTabId ? "page" : undefined}
                    aria-selected={view.announcedSelected(SidebarItem.tab(tab.id), tab.id === view.shownTabId)}
                    onkeydown={(event) => host.pressPinnedKey(event)}
                    onpointerdown={(event) => host.input.press(SidebarItem.tab(tab.id), event)}
                    onclick={(event) => host.activateTab(tab.id, event)}
                    ondblclick={(event) => host.returnToSavedLocation(tab.id, event)}
                    onauxclick={(event) => host.pinnedAuxClick(tab, event)}
                    oncontextmenu={(event) => host.tabContextMenu(tab.id, event)}
                    {...PreviewState.shared.rowEvents(tab.id)}
                    {@attach CommandTooltip.of(() => ({
                        title: view.showsLocked ? undefined : host.tileTitle(tab),
                    }))}
                >
                    <PinnedTileFace
                        {session}
                        {tab}
                        {pageId}
                        spaceId={space.id}
                        onShowPeek={() => host.showTab(tab.id)}
                    />
                </div>
            {/each}
            {#if takesFirst}
                <PinDropPlace form={apart} />
            {:else if view.gapAt(TabPlacement.pinned, null, null)}
                <div
                    class="pin-gap"
                    aria-hidden="true"
                    {@attach (element) => host.input.drag.measurePinGap(element)}
                ></div>
            {/if}
        </PinnedGrid>
    {/if}
{/snippet}
{#snippet pinnedBand()}
    <div class="sidebar-pinned-band">{@render pinnedTabs()}</div>
{/snippet}
{#snippet tabList()}
    <!-- The practice names its saved tabs under a caption, where the window's sidebar has the Space's header. -->
    {#if host.captionsSavedTabs}
        <p class="practice-saved-caption">{host.savedCaption}</p>
    {:else if !hidesTitle}
        <div class={["space-header", !view.showsPins && "without-pins"]}>
            <button
                class="space-header-title"
                onclick={() => host.toggleSavedTabs(space)}
                aria-label={view.savedTabsAriaLabel}
                aria-expanded={view.savedTabsExpanded}
                {...{ "aria-description": view.savedTabsDescription }}
                {@attach ChromeButtonPress.surface}
            >
                <!-- The crest and the chevron share one slot, so the title never shifts as the saved tabs open. -->
                <span class={`space-header-identity${view.savedTabsExpanded ? "" : " collapsed"}`} aria-hidden="true">
                    <span class="space-header-crest">
                        <SpaceIdentityIcon
                            symbol={space.settings.symbol}
                            branding={space.settings.look}
                            paint={space.settings.paint}
                            size={22}
                            takesTextColor={session.paints.iconTakesTextColor(space)}
                        />
                    </span>
                    <span class="space-header-chevron">
                        <SymbolIcon name="chevron.right" size={9} strokeWidth={3} />
                    </span>
                </span>
                <span class="space-name">{space.settings.name}</span>
                {#if space.settings.requiresAuthentication}
                    <span class="space-header-lock" aria-label={host.privateSpaceLabel}>
                        <SymbolIcon name="lock.fill" size={10} strokeWidth={3} />
                    </span>
                {/if}
            </button>
            <ChromeButton
                symbol="ellipsis"
                label={host.spaceActionsLabel}
                hasPopup="menu"
                className="space-header-actions"
                onClick={(button) => host.spaceActions(button)}
            />
        </div>
    {/if}

    <!-- The list scrolls natively and offers Show more tabs when it comes to rest. -->
    <div class="tab-list-scroll">
        <!-- The empty area offers the Space's own actions, and a double click opens a new tab, as on the Mac. -->
        <!-- svelte-ignore a11y_no_static_element_interactions -->
        <div
            class="tab-list"
            {@attach SidebarScrollAffordanceModel.remember(scrollPositions, space.id)}
            oncontextmenu={(event) => host.backgroundContextMenu(event)}
            ondblclick={(event) => host.doubleClickBackground(event)}
            onpointerdown={(event) => windowDrag?.begin(event, live)}
            onpointermove={(event) => windowDrag?.move(event)}
            onpointerup={(event) => windowDrag?.end(event)}
            onpointercancel={(event) => windowDrag?.end(event)}
            onlostpointercapture={(event) => windowDrag?.end(event)}
        >
            <!-- The current tabs always stand under the divider, the New Tab row at their top, as on the Mac. -->
            {#each view.visibleRootLists as list (`${list.section.name}-${list.folderId ?? "root"}`)}
                {@render renderList(list)}
            {/each}
            {#if view.showsFallbackCurrentSection}
                <section class="tab-section current-tabs">{@render clearLine()}{@render newTabRow()}</section>
            {/if}
        </div>
        {#if live}
            <SidebarScrollAffordance dragging={!!view.lift} />
        {/if}
    </div>
{/snippet}
{#snippet ownPiece(piece: LayoutPiece)}
    {@const sizing = layout?.pieces.sizing(piece, LayoutForm.column)}
    <div
        class={["space-piece", (sizing?.growsDown ?? piece.grows) && "grows-down"]}
        data-layout-piece={piece.kind.name}
        style:--piece-weight={piece.weight}
        style:height={sizing?.unitsHeight ? `${sizing.unitsHeight}px` : null}
    >
        {@render SidebarSpaceParts.of(piece, {
            pins: pinnedBand,
            extensions: pinnedExtensions,
            tabs: tabList,
        })?.()}
    </div>
{/snippet}
{#snippet content()}
    {#if !layout}
        {@render pinnedBand()}
        {@render tabList()}
    {:else if layout.side}
        <LayoutSideLinesView items={layout.side.parts.body} side={layout.side} pieces={layout.pieces} own={ownPiece} />
    {:else}
        {@render tabList()}
    {/if}

    {#if live}
        <!-- The selection on its way between the rows and tiles above, over their surfaces and under what they show. -->
        <div class="sidebar-selector" hidden aria-hidden="true">
            <span class="row-selection"></span>
            <span class="pin-ring"></span>
        </div>
    {/if}
{/snippet}
{#if view.showsLocked}
    <!-- A locked Space's page shows blurred and redacted, and takes nothing, as the Mac's. -->
    <div class="space-page-locked" inert aria-hidden="true" data-testid="space-page-locked">
        {@render content()}
    </div>
{/if}
{#if view.showsContent}
    <!-- The Library slides in over the page's pins, header and tabs, as the Mac's strip moves them. -->
    <LibrarySlide opens={view.opensLibrary} {live}>
        {#snippet tabs()}
            {@render content()}
        {/snippet}
        {#snippet library()}
            {#if host.utilities}
                <LibraryPane
                    {session}
                    presentation={host.utilities}
                    {space}
                    {downloads}
                    menus={host.menus.presenter}
                    {live}
                    showsSearch={host.libraryHeadsWithSearch}
                />
            {/if}
        {/snippet}
    </LibrarySlide>
    {#if live && layout?.pieces.pinsPlace}
        <!-- Pinned tabs that stand apart from the page are still its own, to lift and pick with the rest. -->
        {#key layout.pieces.pinsPlace}
            <div class="pins-lodging" {@attach Portal.to(() => layout.pieces.pinsPlace?.element ?? null)}>
                {@render pinnedTabs(layout.pieces.pinsPlace?.form)}
            </div>
        {/key}
    {/if}
{/if}

<style>
    .sidebar-pinned-band {
        display: flex;
        flex: none;
        flex-direction: column;
        gap: var(--crest-space-small);
        margin-inline: calc(-1 * var(--crest-space-small));
        padding-inline: var(--crest-space-small);
    }

    .sidebar-pinned-band:empty {
        display: none;
    }
</style>

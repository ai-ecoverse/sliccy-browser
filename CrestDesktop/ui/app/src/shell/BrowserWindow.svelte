<script lang="ts">
    import { untrack } from "svelte";

    import { LayoutEdge, type SpaceState } from "@crest/contracts";

    import SpaceBoard from "../library/SpaceBoard/SpaceBoard.svelte";
    import { AddressResults, CommandPalette } from "../palette/CommandPalette";
    import ArtworkCreditsSheet from "../spaces/ArtworkCreditsSheet.svelte";
    import SpaceAccessView from "../spaces/SpaceAccessView.svelte";
    import { SpaceContentStrip } from "../spaces/SpaceContentStrip";
    import RecentTabSwitcher from "../switcher/RecentTabSwitcher.svelte";
    import LibraryCornerLayer from "../utilities/Library/LibraryCornerLayer.svelte";
    import { BrowserWindowModel, type BrowserWindowSource } from "./BrowserWindowModel.svelte";
    import DownloadFlights from "./DownloadFlights.svelte";
    import FullscreenDisclosure from "./FullscreenDisclosure.svelte";
    import BottomBar from "./Layout/BottomBar.svelte";
    import LayoutEditor from "./Layout/Editor/LayoutEditor.svelte";
    import FarSide from "./Layout/FarSide.svelte";
    import LayoutCorners from "./Layout/LayoutCorners.svelte";
    import LayoutSidePanel from "./Layout/LayoutSidePanel.svelte";
    import LibraryPanel from "./Layout/LibraryPanel.svelte";
    import TopBar from "./Layout/TopBar.svelte";
    import Notices from "./Notices.svelte";
    import { NoticesModel } from "./NoticesModel.svelte";
    import PageColumns, { type ColumnCard } from "./PageColumns.svelte";
    import PeekLayer from "./PeekLayer.svelte";
    import ExtensionReviewLayer from "./prompts/ExtensionReview.svelte";
    import QuestionSheets from "./questions/QuestionSheets.svelte";
    import ShareSourcePicker from "./ScreenSharing/ShareSourcePicker.svelte";
    import { Sidebar } from "./Sidebar";
    import SidebarDialogLayer from "./SidebarDialogs.svelte";
    import SidebarSlot from "./SidebarSlot.svelte";
    import { SidebarSlotModel } from "./SidebarSlotModel.svelte";
    import { SpaceBanner } from "./SpaceBanner";
    import SpaceCard from "./SpaceCard.svelte";

    const props: BrowserWindowSource = $props();
    const model = untrack(() => new BrowserWindowModel(props));
    // The page overlay and the Space manager take turns drawing this window's notices.
    const notices = new NoticesModel({
        get shell() {
            return model.session.shell;
        },
        get core() {
            return model.session.core;
        },
    });
    const {
        projection,
        layout,
        focus,
        downloads,
        windowSidebar,
        sidebarMenus,
        utilities,
        palette,
        windowPeek,
        pictures,
        recentTabs,
        spaceQuestions,
        windowQuestions,
        menus: windowMenus,
        layers,
        windowLayout,
    } = model;
</script>

<svelte:window onkeydowncapture={(event) => model.captureKey(event)} />

{#if !projection.space}
    <div class="window-loading"></div>
{:else}
    <!-- Inside Crest's own window the title bar is the interface's; in a
       development browser the browser's window has one. -->
    {@const space = projection.space}
    {@const session = model.session}
    {@const browsing = model.browsing}
    {@const shell = session.shell}
    {@const host = model}
    <div
        bind:this={layout.windowRoot}
        role={model.isPrivate ? "region" : undefined}
        aria-label={model.isPrivate ? "Private Browsing" : undefined}
        class={[layout.windowClass(space), layout.treatments.classes]}
        class:paper-selection={layout.appearance.tabs.selectedTabStyle.liesOnPaper}
        class:tint-selected-pins={layout.appearance.tabs.tintsSelectedPins}
        class:dim-unloaded={layout.appearance.tabs.dimsUnloadedTabs}
        class:sidebar-right={windowLayout.side?.edge === LayoutEdge.trailing}
        class:has-no-side={!windowLayout.side}
        class:sidebar-reserved={layout.sidebarReserved}
        class:borderless={layout.appearance.isBorderless}
        class:page-fullscreen={layout.fullscreen.active}
        class:address-aligns-left={layout.appearance.address.alignsLeft}
        class:layout-editing={model.layoutEditor.isPresented}
        class:space-board-presented={model.spaceBoard.isPresented}
        class:space-board-covered={model.spaceBoard.hidesWindow}
        data-native-material={layout.material.isNative}
        style:--window-material-light={layout.material.lightFill}
        style:--window-material-dark={layout.material.darkFill}
        style:--window-material-filter={layout.material.filter}
        data-material-scheme={layout.material.forcedScheme}
        style:--window-inset="{layout.windowInset}px"
        style:--sidebar-gap="{layout.pageSeam}px"
        style:--page-seam="{layout.pageSeam}px"
        style:--page-corner="{layout.pageCorner}px"
        style:--chrome-accent={layout.chromeAccent(space)}
        style:--custom-chrome-accent={layout.customAccent}
        style:--selected-tab-fill={layout.customSelectedFill}
        style:--selected-paper-opacity={layout.appearance.tabs.selectedTabOpacity}
        style:--tab-scale={layout.appearance.tabSize}
        style:--sidebar-corner-radius="{layout.appearance.cornerRadius}px"
        style:--tab-content-scale={layout.appearance.tabContentScale}
        style:--pin-spacing="{layout.appearance.pinSpacing}px"
        style:--sidebar-spacing={layout.appearance.sidebarSpacing.factor}
        style:--sidebar-width="{windowLayout.sideWidth(layout.sidebarWidth)}px"
        style:--title-bar-height="{windowLayout.titleBarHeight}px"
        style:--top-bar-room="{model.edges.topRoom}px"
        style:--hiding-bar-depth="{windowLayout.titleBarDepth}px"
        style:--top-bar-pace={model.edges.top.pace}
        style:--bottom-bar-height="{windowLayout.bottomBarHeight}px"
        style:--side-top="{windowLayout.sideTop}px"
        style:--side-bottom="{windowLayout.sideBottom}px"
        style:--far-side="{windowLayout.farSideWidth}px"
        style:--sidebar-retreat-margin="{SidebarSlotModel.retreatMargin}px"
        style:--pin-fill={layout.treatments.pinFill}
        style:--pin-glow={layout.treatments.pinGlow}
        style:--hover-fill={layout.treatments.hoverFill}
        style:--address-fill={layout.treatments.addressFill}
        style:--address-border={layout.treatments.addressBorder}
    >
        <SpaceBanner spaces={projection.spaces} spaceId={space.id} paints={session.paints} />
        {#if layout.showsSidebar && windowLayout.side}
            <SidebarSlot
                appearance={session.appearance}
                paints={session.paints}
                {layout}
                spaceId={space.id}
                spaces={projection.spaces}
                {shell}
                menuLayer={props.menuLayer}
            >
                {#if model.pieces.sidebarHoldsTabs}
                    <Sidebar
                        {session}
                        {space}
                        spaces={projection.spaces}
                        shownTabId={projection.shownTabId}
                        shownTabs={projection.shownTabs}
                        page={projection.page}
                        pagesByTab={projection.pagesByTab}
                        previews={layers}
                        downloads={shell ? downloads : null}
                        {windowSidebar}
                        {sidebarMenus}
                        utilityPresentation={utilities}
                        pieces={model.pieces}
                    />
                {:else}
                    <LayoutSidePanel side={windowLayout.side} pieces={model.pieces} />
                {/if}
            </SidebarSlot>
        {/if}
        <SpaceContentStrip
            spaces={projection.spaces}
            liveId={space.id}
            appearance={session.appearance}
            paints={session.paints}
            shownPins={projection.shownPins(space.id)}
            embedsPages={!!shell}
            onRest={() => focus.restore()}
        >
            {#snippet render(candidate: SpaceState, live: boolean)}
                <!-- Another Space's cards are its preview in passing, still, as the Mac's. -->
                {@const rowCards = projection.cardsIn(candidate, live)}
                {#snippet overlay()}
                    {#if live}
                        <div class="page-row-overlay">
                            {#if windowSidebar.dialog && !model.spaceBoard.isPresented}
                                <SidebarDialogLayer
                                    {session}
                                    dialog={windowSidebar.dialog}
                                    onDone={() => windowSidebar.answered()}
                                />
                            {/if}
                            <!-- While the Space manager stands over the window, its questions, credits and notices show over it. -->
                            {#if !model.spaceBoard.isPresented}
                                <ArtworkCreditsSheet questions={spaceQuestions} />
                                {#if !windowPeek.peek && !palette.model}
                                    <QuestionSheets questions={windowQuestions} />
                                {/if}
                                <Notices model={notices} />
                            {/if}
                        </div>
                    {/if}
                {/snippet}
                <!-- A locked Space's card holds its lock screen, and none of its pages, until it's unlocked. -->
                {#if projection.isLocked(candidate)}
                    <SpaceAccessView
                        {session}
                        menus={windowMenus}
                        space={candidate}
                        spaces={projection.spaces}
                        passive={!live}
                    >
                        {@render overlay()}
                    </SpaceAccessView>
                {:else}
                    <PageColumns
                        splitColumns={projection.splitColumns}
                        cards={rowCards}
                        focusedTabId={projection.tabIdIn(candidate, live)}
                        accent={candidate.settings.paint.primary}
                        interactive={live}
                        aimedSlot={windowSidebar.input?.drag.splitIndex ?? null}
                        extensionPanels={model.extensionPanels}
                        reorder={{
                            spaceId: candidate.id,
                            enabled: !layout.fullscreen.active && !model.overlaid && !windowPeek.peek,
                        }}
                        onFocus={(tabId, byPointer) => focus.focusCard(tabId, byPointer)}
                    >
                        {#snippet renderCard(tabId: string, card: ColumnCard)}
                            <SpaceCard
                                {host}
                                space={candidate}
                                {tabId}
                                pages={projection.pages}
                                passive={!live}
                                {card}
                            />
                        {/snippet}
                        {@render overlay()}
                    </PageColumns>
                {/if}
            {/snippet}
            {#each windowPeek.peek ? [windowPeek.peek] : [] as shownPeek (shownPeek.pageId)}
                <PeekLayer
                    {session}
                    menus={windowMenus}
                    linkHover={model.linkHover}
                    peek={shownPeek}
                    spaces={projection.spaces}
                    hidden={!windowPeek.isShown}
                    blocked={!!windowQuestions.current && !palette.model}
                    guestCommitted={windowPeek.hasCommitted(shownPeek.pageId)}
                    painted={windowPeek.hasPainted(shownPeek.pageId)}
                    onClose={() => windowPeek.closeFromPointer()}
                    onEscape={() => windowPeek.closeFromKeyboard()}
                    onOpenIn={(spaceId) => windowPeek.promote(spaceId)}
                    exit={windowPeek}
                />
            {/each}
            {#if windowPeek.peek && !palette.model && !model.spaceBoard.isPresented}
                <!-- A window question must take input over the live Peek. -->
                <div class="page-row-overlay">
                    <QuestionSheets questions={windowQuestions} />
                </div>
            {/if}
            {#if model.shareSources.offer}
                {#key model.shareSources.offer.shareId}
                    <ShareSourcePicker
                        {session}
                        sources={model.shareSources}
                        offer={model.shareSources.offer}
                        shownPageId={() => projection.page?.id ?? null}
                    />
                {/key}
            {/if}
        </SpaceContentStrip>
        <!-- The sidebar's edge comes after the page area, whose margin moves the
         window: Chromium lays each box's drag area over those before it. -->
        <div bind:this={layout.edgeHost} class="sidebar-edge-host"></div>
        {#if palette.morph.edit}
            <AddressResults
                edit={palette.morph.edit}
                morph={palette.morph}
                bindings={model.bindings}
                tabs={space.tabs}
            />
        {:else if palette.model}
            {@const bindings = model.currentBindings}
            <CommandPalette model={palette.model} morph={palette.morph} bindings={bindings ?? []} tabs={space.tabs} />
        {/if}
        <DownloadFlights
            downloads={model.liveDownloads}
            profileId={space.profileId}
            shows={layers.showsDownloadFlights}
            {utilities}
        />
        {#if recentTabs.held}
            {#key recentTabs.held.key}
                <RecentTabSwitcher
                    {session}
                    spaces={projection.spaces}
                    pagesByTab={projection.pagesByTab}
                    {pictures}
                    start={recentTabs.held.start}
                    register={(controls) => recentTabs.register(controls)}
                    onEnd={() => recentTabs.end()}
                />
            {/key}
        {/if}
        <!-- Where the keyboard goes while the recent-tab switcher is held, from the first press on. -->
        <div
            bind:this={recentTabs.keys}
            class="recent-tabs-keys"
            tabindex="-1"
            aria-hidden="true"
            onkeydown={(event) => recentTabs.keyDown(event)}
            onfocusout={() => recentTabs.lostKeys()}
        ></div>
        {#if palette.model && !model.spaceBoard.isPresented}
            <!-- A window question must take input over the open address field too. -->
            <div class="window-dialog-layer over-palette">
                <QuestionSheets questions={windowQuestions} />
            </div>
        {/if}
        <ExtensionReviewLayer {session} />
        <!-- The title bar comes last: Chromium lays each box's drag area over
         those before it and doesn't clip them to scrolling, so a page or
         list scrolled up beneath the title bar would otherwise take back
         the stretch that moves the window. -->
        <LibraryPanel pieces={model.pieces} />
        {#if model.edges.far}<FarSide pieces={model.pieces} reveal={model.edges.far} />{/if}
        <LayoutCorners pieces={model.pieces} />
        <BottomBar pieces={model.pieces} reveal={model.edges.bottom} />
        <TopBar {shell} pieces={model.pieces} reveal={model.edges.top} />
        {#if !model.pieces.sidebarHoldsLibrary}<LibraryCornerLayer corner={model.pieces.corner} />{/if}
        <!-- The layout editor comes after the title bar as the Space manager does, for its buttons' presses. -->
        {#if model.layoutEditor.isPresented}
            <LayoutEditor presentation={model.layoutEditor} pieces={model.pieces} chrome={layout} />
        {/if}
        <!-- The Space manager comes after the title bar, so its bar's buttons keep their presses where
         Chromium lays each box's drag area over those before it; the caption buttons stay above it. -->
        {#if model.spaceBoard.keepsBoard}
            <SpaceBoard {host} {notices} />
        {/if}
        <FullscreenDisclosure fullscreen={layout.fullscreen} />
    </div>
{/if}

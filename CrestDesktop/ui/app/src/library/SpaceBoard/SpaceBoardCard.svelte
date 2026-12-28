<script lang="ts">
    import { untrack } from "svelte";

    import type { SpaceState } from "@crest/contracts";

    import ChromeButton from "../../shell/ChromeButton.svelte";
    import SidebarSpacePage from "../../shell/Sidebar/SidebarSpacePage.svelte";
    import { BannerLayers } from "../../shell/SpaceBanner";
    import SpaceAccessView from "../../spaces/SpaceAccessView.svelte";
    import { SpaceBoardCardSidebar } from "./SpaceBoardCardSidebar.svelte";
    import { SpaceBoardMetrics } from "./SpaceBoardMetrics";
    import type { SpaceBoardModel } from "./SpaceBoardModel.svelte";
    import { SpaceBoardText } from "./SpaceBoardText";

    /**
     * A Space as a card of the Space manager, as the Mac's
     * `BrowserSpaceBoardCard`: the Space's page of the sidebar on the
     * floating sidebar's card, in its Space's look and ink, with a strip at
     * its foot holding the trash, a grabber and the gear, whose menu offers
     * everything Settings offers for the Space. A locked Space's card stays
     * blurred under the prompt to unlock it. It lies in its place on the
     * board, slides in as the cards are dealt, and moves to the board's first
     * place, or drops away below it, as a Space's settings open; the card
     * under a group lies behind its primary's.
     */
    let { board, space, index }: { board: SpaceBoardModel; space: SpaceState; index: number } = $props();
    const host = untrack(() => new SpaceBoardCardSidebar(board, () => space));
    const outlineId = $props.id();
    const members = $derived(board.trays.members(space.id));
    const locked = $derived(board.isLocked(space));
    const ink = $derived(board.readsLight(space) ? "reads-light" : "reads-dark");
</script>

<div
    class="space-board-slot"
    style:width="{board.cardWidth}px"
    style:height="{board.cardHeight}px"
    style:transform="translateX({board.place(index, space.id)}px)"
    style:transition={board.placeTransition(space.id)}
    style:z-index={board.layer(index, space.id)}
    data-testid="space-board-card-slot"
>
    <div
        class="space-board-deal"
        style:translate="{board.dealOffset(index)}px 0"
        style:opacity={board.dealOpacity()}
        style:transition={board.dealTransition(index)}
    >
        <div
            class="space-board-focus"
            style:translate={board.focusOffset(index)}
            style:opacity={board.isAway(index) ? 0 : 1}
            style:transition={board.focusTransition(index)}
            inert={board.isAway(index)}
        >
            {#if members !== null}
                <!-- BrowserSpaceBoardGroupTray: the card under the group, in its primary's look. -->
                <div
                    class="space-board-tray"
                    aria-hidden="true"
                    style:width="{board.trayWidth(members)}px"
                    style:opacity={board.isEditing ? 0 : 1}
                    style:transition={board.trayTransition}
                    style:--tray-rim={board.trayRim(space)}
                >
                    <div class="sidebar-card-dressing">
                        <div class="space-banner">
                            <div class="space-banner-layer">
                                <BannerLayers
                                    branding={board.session.paints.lookOf(space)}
                                    paint={board.session.paints.of(space)}
                                    width={board.trayWidth(members)}
                                    height={board.cardHeight + 2 * SpaceBoardMetrics.groupTrayPadding}
                                />
                            </div>
                        </div>
                        <div class="sidebar-card-sheen"></div>
                    </div>
                </div>
            {/if}
            <!-- svelte-ignore a11y_no_static_element_interactions -->
            <div
                class={["space-board-card", "sidebar", ink]}
                aria-label={space.settings.name}
                style:--sidebar-corner-radius="{board.session.appearance.current.cornerRadius}px"
                style:--chrome-accent={board.accent(space)}
                data-testid="space-board-card"
                data-space-id={space.id}
                onpointerdown={(event) => board.pressCard(event)}
            >
                <div class="sidebar-card-dressing" aria-hidden="true">
                    <div class="space-banner">
                        <div class="space-banner-layer">
                            <BannerLayers
                                branding={board.session.paints.lookOf(space)}
                                paint={board.session.paints.of(space)}
                                width={board.cardWidth}
                                height={board.cardHeight}
                            />
                        </div>
                    </div>
                    <div class="sidebar-card-sheen"></div>
                </div>
                <div class="space-pages">
                    <div class={["space-page", ink]} data-space-page={space.id}>
                        <SidebarSpacePage
                            session={board.session}
                            {host}
                            {space}
                            live
                            pagesByTab={board.pagesByTab}
                            page={null}
                            downloads={null}
                            scrollPositions={board.scrollPositions}
                            {outlineId}
                        />
                    </div>
                </div>
                {#if locked}
                    <SpaceAccessView
                        session={board.session}
                        menus={board.windowMenus}
                        {space}
                        spaces={[]}
                        passive={false}
                        overlay
                    />
                {/if}
                {#if !board.isEditing}
                    <!-- svelte-ignore a11y_no_static_element_interactions -->
                    <div
                        class="space-board-foot"
                        style:height="{SpaceBoardMetrics.grabberStripHeight}px"
                        oncontextmenu={(event) => board.footMenu(space.id, locked, event)}
                    >
                        <div
                            class="space-board-grabber"
                            aria-label={SpaceBoardText.moveSpace}
                            data-testid="space-board-grabber"
                            onpointerdown={(event) => board.pressGrabber(event)}
                        >
                            <span
                                class="space-board-grabber-bar"
                                style:width="{SpaceBoardMetrics.grabberWidth}px"
                                style:height="{SpaceBoardMetrics.grabberHeight}px"
                            ></span>
                        </div>
                        {#if !locked}
                            <ChromeButton
                                symbol="trash"
                                label={SpaceBoardText.deleteSpace}
                                className="space-board-delete"
                                disabled={!board.canDelete()}
                                onClick={() => board.deleteSpace(space.id)}
                            />
                            <ChromeButton
                                symbol="gearshape"
                                label={SpaceBoardText.spaceSettings}
                                className="space-board-gear"
                                onClick={() => board.openSettings(space.id)}
                            />
                        {/if}
                    </div>
                {/if}
            </div>
        </div>
    </div>
</div>

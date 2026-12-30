<script lang="ts">
    import { untrack } from "svelte";

    import type { SpaceState } from "@crest/contracts";

    import { Presence } from "../../animation/Presence";
    import type { BrowserWindowModel } from "../../shell/BrowserWindowModel.svelte";
    import ChromeButton from "../../shell/ChromeButton.svelte";
    import Notices from "../../shell/Notices.svelte";
    import type { NoticesModel } from "../../shell/NoticesModel.svelte";
    import QuestionSheets from "../../shell/questions/QuestionSheets.svelte";
    import LiftPreview from "../../shell/Sidebar/LiftPreview.svelte";
    import SidebarDialogLayer from "../../shell/SidebarDialogs.svelte";
    import ArtworkCreditsSheet from "../../spaces/ArtworkCreditsSheet.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import SpaceBoardCard from "./SpaceBoardCard.svelte";
    import { SpaceBoardMetrics } from "./SpaceBoardMetrics";
    import { SpaceBoardModel } from "./SpaceBoardModel.svelte";
    import SpaceBoardOptions from "./SpaceBoardOptions.svelte";
    import SpaceBoardSettings from "./SpaceBoardSettings.svelte";
    import { SpaceBoardSettingsModel } from "./SpaceBoardSettingsModel.svelte";
    import { SpaceBoardText } from "./SpaceBoardText";
    import "./space-board.css";

    /**
     * The Space manager over the window, as the Mac's `BrowserSpaceManager`
     * and `BrowserSpaceBoard`: Settings' ground growing in over the window as
     * the window's own view shrinks away, its bar of options, New Space and
     * Done, and the board of every Space's card, with the card that adds one,
     * which slide in from the trailing edge. A Space's settings open beside
     * its card. It stays built once it has opened, out of sight, layout and
     * reach while it is closed.
     */
    let { host, notices }: { host: BrowserWindowModel; notices: NoticesModel } = $props();
    const state = untrack(() => host.spaceBoard);
    const board = untrack(
        () =>
            new SpaceBoardModel({
                get session() {
                    return host.session;
                },
                get state() {
                    return host.spaceBoard;
                },
                get spaces() {
                    return host.projection.spaces;
                },
                get shownTabs() {
                    return host.projection.shownTabs;
                },
                get pagesByTab() {
                    return host.projection.pagesByTab;
                },
                get sidebarWidth() {
                    return host.layout.sidebarWidth;
                },
                get windowRoot() {
                    return host.layout.windowRoot;
                },
                get pageFillsScreen() {
                    return host.layout.fullscreen.active;
                },
                get menus() {
                    return host.menus;
                },
                get contents() {
                    return host.contents;
                },
                get modifiers() {
                    return host.modifiers;
                },
                get questions() {
                    return host.windowQuestions;
                },
                get spaceQuestions() {
                    return host.spaceQuestions;
                },
                restoreFocus: () => host.focus.restore(),
                spaceAccent: (space: SpaceState) => host.layout.spaceAccent(space),
            }),
    );
</script>

<div
    bind:this={state.element}
    class={[
        "space-board",
        state.isPresented && "presented",
        state.hidesWindow && "takes-pointer",
        board.isEditing && "editing",
    ]}
    role="region"
    tabindex="-1"
    aria-label={SpaceBoardText.spaces}
    aria-hidden={!state.isPresented}
    inert={!state.isPresented}
    data-testid="space-board"
>
    <div
        class="space-board-ground"
        style:scale={board.groundScale}
        style:opacity={state.covers ? 1 : 0}
        style:transition={board.crossfade(["scale", "opacity"])}
    ></div>
    <header
        class="space-board-bar"
        style:height="{SpaceBoardMetrics.barHeight}px"
        style:opacity={state.covers ? 1 : 0}
        style:transition={board.crossfade(["opacity"])}
    >
        <h2 class="space-board-title">{SpaceBoardText.spaces}</h2>
        <SpaceBoardOptions session={host.session} {state} />
        <button
            type="button"
            class="crest-capsule-button secondary"
            data-testid="space-manager-new-space"
            disabled={!board.addsSpaces}
            onclick={() => void board.addSpace()}
        >
            <SymbolIcon name="plus" size={13} />{SpaceBoardText.newSpace}
        </button>
        <button
            type="button"
            class="crest-capsule-button primary"
            data-testid="space-manager-done"
            onclick={() => state.done()}
        >
            {SpaceBoardText.done}
        </button>
    </header>
    <div
        class="space-board-body"
        style:top="{SpaceBoardMetrics.barHeight}px"
        style:opacity={state.showsBoard ? 1 : 0}
        style:transition={board.boardFade}
    >
        <div
            bind:this={board.scroller}
            bind:clientWidth={board.width}
            bind:clientHeight={board.height}
            class="space-board-scroller"
            onscroll={() => board.scrolled()}
            {@attach (element) => board.takeWheel(element)}
        >
            <div
                bind:this={board.owner.element}
                class="space-board-cards"
                style:width="{board.contentWidth}px"
                style:--sidebar-drop-room={board.lift && `${board.lift.room}px`}
            >
                {#each board.ordered as space, index (space.id)}
                    <SpaceBoardCard {board} {space} {index} />
                {/each}
                <!-- BrowserSpaceBoardNewSpaceCard: after the last Space's card, as large, on the ground. -->
                <div
                    class="space-board-slot"
                    style:width="{board.cardWidth}px"
                    style:height="{board.cardHeight}px"
                    style:transform="translateX({board.endPlace}px)"
                    style:transition={board.placeTransition("")}
                    style:z-index={board.endLayer}
                >
                    <div
                        class="space-board-deal"
                        style:translate="{board.dealOffset(board.ordered.length)}px 0"
                        style:opacity={board.dealOpacity()}
                        style:transition={board.dealTransition(board.ordered.length)}
                    >
                        <div
                            class="space-board-focus"
                            style:translate={board.focusOffset(board.ordered.length)}
                            style:opacity={board.isAway(board.ordered.length) ? 0 : 1}
                            style:transition={board.focusTransition(board.ordered.length)}
                            inert={board.isAway(board.ordered.length)}
                        >
                            <ChromeButton
                                label={SpaceBoardText.newSpace}
                                className="space-board-new-space"
                                disabled={!board.addsSpaces}
                                onClick={() => void board.addSpace()}
                            >
                                <SymbolIcon name="plus" size={20} />
                                <span>{SpaceBoardText.newSpace}</span>
                            </ChromeButton>
                        </div>
                    </div>
                </div>
            </div>
        </div>
        {#if board.edited}
            <div
                class="space-board-settings"
                style:left="{board.stride + SpaceBoardMetrics.margin}px"
                in:Presence.transition={SpaceBoardSettingsModel.entrance}
                out:Presence.transition={SpaceBoardSettingsModel.exit}
            >
                <SpaceBoardSettings session={host.session} menus={host.menus} spaces={host.projection.spaces} {state} />
            </div>
        {/if}
    </div>
    {#if board.lift}
        <LiftPreview
            session={host.session}
            drag={board.input.drag}
            lift={board.lift}
            tab={board.liftedTab}
            folder={board.liftedFolder}
            pageId={board.liftedPageId}
        />
    {/if}
    <!-- What the window asks while the Space manager covers it shows over the board. -->
    {#if state.isPresented}
        <div class="page-row-overlay space-board-overlay" style:top="{SpaceBoardMetrics.barHeight}px">
            {#if host.windowSidebar.dialog}
                <SidebarDialogLayer
                    session={host.session}
                    dialog={host.windowSidebar.dialog}
                    onDone={() => host.windowSidebar.answered()}
                />
            {/if}
            {#if board.owner.dialog}
                <SidebarDialogLayer
                    session={host.session}
                    dialog={board.owner.dialog}
                    onDone={() => board.owner.answered()}
                />
            {/if}
            <ArtworkCreditsSheet questions={host.spaceQuestions} />
            <QuestionSheets questions={host.windowQuestions} />
            <Notices model={notices} />
        </div>
    {/if}
</div>

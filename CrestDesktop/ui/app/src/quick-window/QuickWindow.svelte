<script lang="ts">
    import { untrack } from "svelte";

    import { BrowserCommand, DesignGlyph, PeekLabel } from "@crest/contracts";

    import { CommandTooltip } from "../keys/CommandTooltip.svelte";
    import { CommandPalette } from "../palette/CommandPalette";
    import type { Session } from "../Session";
    import type { MenuLayer } from "../shell/ContextMenu/MenuLayer.svelte";
    import DeveloperPage from "../shell/DeveloperTools/DeveloperPage.svelte";
    import EmbeddedPage from "../shell/EmbeddedPage.svelte";
    import FullscreenDisclosure from "../shell/FullscreenDisclosure.svelte";
    import NavigationButtons from "../shell/NavigationButtons.svelte";
    import Notices from "../shell/Notices.svelte";
    import { NoticesModel } from "../shell/NoticesModel.svelte";
    import PagePermission from "../shell/prompts/PagePermission.svelte";
    import QuestionSheets from "../shell/questions/QuestionSheets.svelte";
    import ShareSourcePicker from "../shell/ScreenSharing/ShareSourcePicker.svelte";
    import AddressField from "../shell/Sidebar/AddressField.svelte";
    import { SpaceBanner } from "../shell/SpaceBanner";
    import { SurfaceFocus } from "../shell/SurfaceFocus";
    import WindowControls from "../shell/WindowControls.svelte";
    import SpaceAccessView from "../spaces/SpaceAccessView.svelte";
    import { SpaceIdentityIcon } from "../spaces/SpaceIdentity";
    import SymbolIcon from "../SymbolIcon.svelte";
    import { QuickWindowModel } from "./QuickWindowModel.svelte";

    /**
     * A Quick Window, as the Mac's `BrowserQuickWindowWindowSurface`: one page
     * of a Space in a compact window over its Space's colours, its bar holding
     * the page's navigation, its address and Open In, and the window's buttons.
     */
    let { session, menuLayer }: { session: Session; menuLayer: MenuLayer } = $props();

    const model = new QuickWindowModel(
        untrack(() => session),
        untrack(() => menuLayer),
    );
    const notices = new NoticesModel({
        get shell() {
            return model.shell;
        },
        get core() {
            return session.core;
        },
    });
    const space = $derived(model.space);
    const palette = $derived(model.palette.model);
</script>

<svelte:window onkeydowncapture={(event) => model.fullscreen.exitOnEscape(event)} />

<div
    class="quick-window"
    class:page-fullscreen={model.fullscreen.active}
    role="dialog"
    aria-label={BrowserCommand.newQuickWindow.title}
    tabindex="-1"
    {@attach SurfaceFocus.hold(false)}
    class:reads-light={model.readsLight}
    class:reads-dark={!model.readsLight}
    class:borderless={model.borderless}
    style:--chrome-accent={model.accent}
    style:--quick-page-inset={model.pageInset}
    onpointerdown={() => model.recordActivity()}
    onkeydown={() => model.recordActivity()}
>
    <SpaceBanner spaces={model.backdropSpaces} spaceId={space?.id ?? ""} paints={session.paints} />
    <header class="quick-bar">
        <NavigationButtons
            browsing={model.browsing}
            menus={model.menus}
            windowId={session.shellWindowId}
            page={model.page}
        />
        <div class="quick-address page-address-host">
            <AddressField
                space={model.spaceId}
                address={model.address}
                displayAddress={model.displayAddress}
                route={model.displayAddress?.route ?? null}
                oneLine={false}
                site={null}
                reader={model.readerControl}
                secure={model.secure}
                resident={!!model.page}
                loading={model.loading}
                progress={model.progress}
                accent="var(--chrome-accent)"
                activate={() => model.palette.editLocation()}
            />
        </div>
        <div
            class="quick-destination peek-destination"
            class:reads-light={model.destinationReadsLight}
            style:--peek-tint={model.destinationTint}
        >
            <button
                class="peek-open-in"
                disabled={!model.canKeep}
                onclick={() => model.keepHere()}
                {@attach CommandTooltip.of(() => ({ title: model.destinationHelp }))}
            >
                {#if space}
                    <SpaceIdentityIcon
                        symbol={space.settings.symbol}
                        branding={space.settings.look}
                        paint={space.settings.paint}
                        size={DesignGlyph.paletteIntent.size}
                        takesTextColor
                    />
                {:else}
                    <SymbolIcon name="square.grid.2x2" size={DesignGlyph.paletteIntent.size} />
                {/if}
                <span class="quick-destination-title">{model.destinationTitle}</span>
            </button>
            {#if space}
                <span class="peek-destination-separator" aria-hidden="true"></span>
                <button
                    class="peek-destination-menu"
                    aria-haspopup="menu"
                    aria-label={PeekLabel.chooseDestinationSpace.text}
                    {...{ "aria-description": model.destination }}
                    disabled={!model.canKeep}
                    onclick={(event) => model.chooseDestination(event.currentTarget)}
                    {@attach CommandTooltip.of(() => ({ title: PeekLabel.openInAnotherSpace.text }))}
                >
                    <SymbolIcon name="chevron.down" size={DesignGlyph.menuAccessory.size} />
                </button>
            {/if}
        </div>
        <WindowControls shell={model.shell} />
    </header>
    <div class="quick-page" bind:this={model.pageHost}>
        {#if model.isLocked && space}
            <SpaceAccessView
                {session}
                menus={model.menus}
                {space}
                spaces={[]}
                passive={false}
                overlay
                onUnlock={() => void model.unlock()}
            />
        {:else if model.pageId}
            {#key model.pageId}
                <DeveloperPage
                    {session}
                    pageId={model.pageId}
                    active={true}
                    failure={model.failure}
                    commands={model}
                    menus={model.menus}
                >
                    {#snippet surface(fixedViewport)}
                        {#if !model.failureReplacesPage}
                            <EmbeddedPage {session} pageId={model.pageId} passive={false} {fixedViewport} />
                        {/if}
                    {/snippet}
                </DeveloperPage>
            {/key}
        {/if}
        {#if model.pageId && !model.isLocked}
            <PagePermission {session} pageId={model.pageId} isCovered={Boolean(palette)} />
        {/if}
        {#if model.still.image && !model.isLocked}
            <img class="quick-still" src={model.still.image.url} alt="" draggable={false} />
        {/if}
        {#if model.shareSources.offer}
            {#key model.shareSources.offer.shareId}
                <ShareSourcePicker
                    {session}
                    sources={model.shareSources}
                    offer={model.shareSources.offer}
                    shownPageId={() => model.pageId}
                />
            {/key}
        {/if}
    </div>
    <div class="quick-overlay">
        <Notices model={notices} />
    </div>
    {#if palette}
        <CommandPalette
            model={palette}
            morph={model.palette.morph}
            bindings={session.state.shortcuts?.bindings ?? []}
            tabs={space?.tabs ?? []}
        />
    {/if}
    <!-- A question must take input over the open address field too, and leaves the window's buttons in front. -->
    <div class="window-dialog-layer over-palette">
        <QuestionSheets questions={model.questions} />
    </div>
    <FullscreenDisclosure fullscreen={model.fullscreen} />
</div>

<style>
    /* The window's bar over its Space's colours moves the window, as the Mac's
       Quick Window background does; only what can be pressed takes no part. */
    .quick-window {
        position: relative;
        /* The Space's backdrop lies beneath the window's parts, never beneath the document's ground. */
        isolation: isolate;
        display: grid;
        grid-template-rows: auto minmax(0, 1fr);
        height: 100%;
        overflow: hidden;
        color: var(--fg);
        -webkit-app-region: drag;
    }

    .quick-bar {
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
        min-width: 0;
        padding-block-start: var(--crest-space-small);
        padding-inline-start: var(--crest-space-small);
    }

    /* Each part takes its own place, so the window's buttons stand over what covers the rest of the bar. */
    .quick-bar > :global(:not(.window-controls)) {
        z-index: 2;
    }

    .quick-bar :global(button) {
        -webkit-app-region: no-drag;
    }

    .quick-bar :global(.window-controls) {
        height: var(--crest-layout-address-field-height);
    }

    .quick-address {
        flex: 1 1 auto;
        min-width: 0;
        margin-inline-start: 0;
    }

    .quick-destination {
        flex: 0 1 auto;
        height: var(--crest-layout-address-field-height);
        border-radius: var(--crest-radius-control);
        box-shadow: none;
        -webkit-app-region: no-drag;
    }

    .quick-destination :global(.peek-open-in) {
        padding-inline: var(--crest-layout-quick-destination-inset) var(--crest-space-small);
    }

    .quick-destination-title {
        max-width: var(--crest-layout-quick-destination-title-width);
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
    }

    .quick-destination :global(.peek-destination-menu) {
        width: var(--crest-layout-quick-destination-menu-width);
    }

    .quick-destination :global(button:disabled) {
        opacity: var(--crest-opacity-disabled);
    }

    .quick-page {
        position: relative;
        z-index: 1;
        margin: var(--crest-space-small) var(--quick-page-inset) var(--quick-page-inset);
        overflow: hidden;
        border-radius: var(--page-corner);
        box-shadow: var(--crest-elevation-page);
        -webkit-app-region: no-drag;
    }

    .borderless .quick-page {
        border-radius: 0;
        box-shadow: none;
    }

    @media (forced-colors: active) {
        .quick-window:not(.borderless) .quick-page {
            outline: 1px solid CanvasText;
        }

        .quick-window :global(.palette-layer .palette-card) {
            outline: none !important;
        }

        .quick-window :global(.palette-glass) {
            visibility: visible;
            background: Canvas;
            outline: 1px solid CanvasText;
            outline-offset: -1px;
            backdrop-filter: none;
        }

        .quick-window :global(.palette-card:has(.palette-input input:focus) .palette-glass) {
            outline: var(--keyboard-focus-width) solid Highlight;
            outline-offset: calc(-1 * var(--keyboard-focus-width));
        }
    }

    /* A locked Space's window has no page for its lock screen to lie over. */
    .quick-page :global(.space-access.overlay) {
        background: linear-gradient(var(--access-tint), var(--access-tint)), var(--access-surface);
    }

    .quick-still {
        position: absolute;
        inset: 0;
        width: 100%;
        height: 100%;
        object-fit: cover;
        object-position: left top;
        pointer-events: none;
    }

    .quick-overlay {
        position: absolute;
        inset: 0;
        z-index: 3;
        pointer-events: none;
        -webkit-app-region: initial;
    }
</style>

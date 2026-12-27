<script lang="ts">
    import { untrack } from "svelte";

    import { BrowserCommand, SiteControlLabel } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import { Button } from "../../settings/controls";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import MenuIconView from "../ContextMenu/MenuIconView.svelte";
    import { SiteExtensionsList, SiteExtensionsSection } from "../ExtensionActions";
    import TabIcon from "../Sidebar/TabIcon.svelte";
    import { SurfaceFocus } from "../SurfaceFocus";
    import Permissions from "./Permissions.svelte";
    import SiteBlocking from "./SiteBlocking.svelte";
    import SiteControlActionsPage from "./SiteControlActionsPage.svelte";
    import SiteControlActionTiles from "./SiteControlActionTiles.svelte";
    import { SiteControlPanelModel, type SiteControlPanelSource } from "./SiteControlPanelModel.svelte";
    import SiteControlQrPage from "./SiteControlQrPage.svelte";
    import SiteControlRow from "./SiteControlRow.svelte";
    import SiteControlToggleTile from "./SiteControlToggleTile.svelte";
    import SitePermissionRequest from "./SitePermissionRequest.svelte";

    let source: SiteControlPanelSource = $props();
    const model = untrack(() => new SiteControlPanelModel(source));
    const reader = $derived(source.reader?.state);
</script>

{#if model.content}
    {@const content = model.content}
    {@const waiting = model.waiting}
    {@const arrow = model.arrow}
    {@const qrLink = source.popover.qrLink}
    {@const nav = content.navigation}
    {@const page = model.page}
    {@const link = model.pageLink}
    <div
        bind:this={model.element}
        class="site-control-panel"
        role={waiting ? "alertdialog" : "dialog"}
        aria-label={waiting?.title ?? SiteControlLabel.controls.text}
        {@attach SurfaceFocus.hold(false)}
        tabindex="-1"
        style:--site-control-left={model.leftOffset}
        style:--site-control-top={model.topOffset}
        style:--site-control-width="{model.preferredWidth}px"
        style:--site-control-max-height={model.maxHeight}
        style:transform-origin={arrow?.origin}
        style:border-top-left-radius={arrow?.corners.topLeft}
        style:border-top-right-radius={arrow?.corners.topRight}
        style:border-bottom-left-radius={arrow?.corners.bottomLeft}
        style:border-bottom-right-radius={arrow?.corners.bottomRight}
        transition:Presence.surface|global={model.presence}
    >
        {#if arrow}
            <svg
                class="site-control-arrow"
                width="28"
                height="11"
                viewBox="0 0 28 11"
                style:left={arrow.left}
                style:top={arrow.top}
                style:bottom={arrow.bottom}
                style:transform={arrow.transform}
                aria-hidden="true"
            >
                <path
                    d="M0 11c4 0 6.5-1.6 8.6-3.7l3.6-3.6a2.5 2.5 0 0 1 3.6 0l3.6 3.6C21.5 9.4 24 11 28 11z"
                    fill="currentColor"
                />
            </svg>
        {/if}
        <div class="site-control-frame" style:height={model.pageHeight}>
            {#if qrLink}
                <div class="site-control-content subpage" transition:Presence.surface={model.subpagePresence}>
                    <SiteControlQrPage
                        link={qrLink}
                        host={content.host}
                        onBack={() => model.back()}
                        onCopy={() => model.actions.copyLink(qrLink)}
                        keysActHere={model.keysActHere(BrowserCommand.copyPageLink)}
                    />
                </div>
            {:else if page && link}
                {@const view = page.view({
                    moreActions,
                    connection,
                    extensions: extensionsPage,
                    blocking: blockingPage,
                    permissions,
                    siteData,
                    downloads,
                })}
                <div class="site-control-content page" transition:Presence.surface={model.subpagePresence}>
                    <div class="page-header">
                        <button
                            type="button"
                            class="quiet-button"
                            data-site-back
                            aria-label={SiteControlLabel.back.text}
                            onclick={() => model.back()}
                        >
                            <SymbolIcon name="chevron.left" role={glyphs.compactControl} />
                        </button>
                        <div class="page-title">
                            <h2>{model.pageTitle(link)}</h2>
                            {#if link.host}<span class="site-control-host">{link.host}</span>{/if}
                        </div>
                        {#if page.canEdit}
                            <button
                                type="button"
                                class="quiet-button edit"
                                aria-label={model.editLabel}
                                onclick={() => model.toggleEditing()}
                            >
                                <SymbolIcon name={model.editSymbol} role={glyphs.compactControl} />
                            </button>
                        {/if}
                    </div>
                    {#if page.scrolls}
                        <div class="site-control-scroll">{@render view()}</div>
                    {:else}
                        {@render view()}
                    {/if}
                </div>
            {:else}
                <div
                    class="site-control-content"
                    bind:offsetHeight={model.rootHeight}
                    transition:Presence.surface={model.rootPresence}
                >
                    <div class="identity">
                        <span class="identity-icon site-control-card">
                            {#if source.tab}
                                <TabIcon
                                    session={source.session}
                                    pageId={content.target.pageId}
                                    tab={source.tab}
                                    size={glyphs.paletteFavicon.size}
                                />
                            {:else}
                                <SymbolIcon name="globe" role={glyphs.paletteResult} />
                            {/if}
                        </span>
                        <div class="site-control-header">
                            {#if content.host && nav.connection}
                                {@const link = nav.connection}
                                <button
                                    type="button"
                                    class="connection-link"
                                    aria-label={model.connectionName}
                                    data-site-page={link.title.name}
                                    onclick={() => model.open(link)}
                                >
                                    <SymbolIcon
                                        name={content.connection.addressSymbol}
                                        role={glyphs.addressSecurity}
                                        class={content.connection.tone?.name}
                                    />
                                    <span class="site-control-title">{content.host}</span>
                                    <SymbolIcon name="chevron.right" role={glyphs.badge} />
                                </button>
                                {#if content.heading !== content.host}
                                    <span class="site-control-host">{content.heading}</span>
                                {/if}
                            {:else}
                                <span class="site-control-title">{content.heading}</span>
                                {#if nav.connection}
                                    {@const link = nav.connection}
                                    <button
                                        type="button"
                                        class="connection-link quiet"
                                        aria-label={model.connectionName}
                                        data-site-page={link.title.name}
                                        onclick={() => model.open(link)}
                                    >
                                        <SymbolIcon name={content.connection.addressSymbol} role={glyphs.badge} />
                                        <span class="site-control-host">{content.connection.title}</span>
                                        <SymbolIcon name="chevron.right" role={glyphs.badge} />
                                    </button>
                                {/if}
                            {/if}
                        </div>
                        {#if nav.space}
                            {@const space = nav.space}
                            {#if space.menu}
                                {@const menu = space.menu}
                                <button
                                    type="button"
                                    class="space-chip"
                                    aria-haspopup="menu"
                                    aria-label={SiteControlLabel.spaceChip.text.replace("%@", space.name)}
                                    onclick={(event) => model.openSpaceMenu(event.currentTarget, menu)}
                                    {@attach CommandTooltip.of(() => ({
                                        title: SiteControlLabel.openInAnotherSpace.text,
                                    }))}
                                >
                                    <MenuIconView icon={space.icon} />
                                    <span>{space.name}</span>
                                    <SymbolIcon name="chevron.down" role={glyphs.badge} />
                                </button>
                            {:else}
                                <span class="space-chip">
                                    <MenuIconView icon={space.icon} /><span>{space.name}</span>
                                </span>
                            {/if}
                        {/if}
                    </div>
                    <div class="site-control-scroll">
                        {#if content.actions.length}
                            <SiteControlActionTiles {model} target={content.target} />
                        {/if}
                        {#if waiting}
                            {#key waiting.promptId}
                                <SitePermissionRequest {waiting} />
                            {/key}
                        {/if}
                        {#if model.shownNotice}
                            {@const shownNotice = model.shownNotice}
                            {@const cue = shownNotice.presentation}
                            <div class="site-popup-notice" role="group" aria-label={cue.title}>
                                <span class="site-popup-title">
                                    <SymbolIcon name={cue.symbol} role={glyphs.row} />
                                    {cue.title}
                                </span>
                                <span class="site-popup-guidance">{cue.guidance}</span>
                                {#if cue.allowTitle}
                                    <Button
                                        classes="setup-button primary site-popup-allow"
                                        label={cue.allowAccessibilityTitle ?? undefined}
                                        title={cue.allowHint ?? undefined}
                                        onClick={() => model.actions.allow(shownNotice)}
                                    >
                                        {cue.allowTitle}
                                    </Button>
                                {/if}
                            </div>
                        {/if}
                        {#if model.showsExtensions}
                            <SiteExtensionsSection
                                session={source.session}
                                menus={source.menus}
                                space={source.space}
                                pageId={content.target.pageId}
                                pageKey={model.extensionPageKey}
                                prepared={source.popover.preparedExtensions}
                                install={model.extensionInstall}
                                onRun={(run) => model.actions.runExtension(run)}
                            />
                        {/if}
                        {#if nav.blocking}
                            {@const blocking = nav.blocking}
                            <SiteControlToggleTile
                                title={blocking.link.title.text}
                                command={BrowserCommand.toggleContentBlocking}
                                symbol={blocking.link.symbol}
                                isOn={content.blocking?.switch.isOn ?? false}
                                state={blocking.state}
                                enabled={!!content.blocking}
                                wide
                                more={{
                                    label: SiteControlLabel.options.text.replace("%@", blocking.link.title.text),
                                    page: blocking.link.title.name,
                                    open: () => model.open(blocking.link),
                                }}
                                onToggle={() => model.toggleBlocking()}
                            />
                        {/if}
                        {#if reader}
                            <div class="toggles">
                                <SiteControlToggleTile
                                    title={reader.siteControlsTitle}
                                    command={BrowserCommand.toggleReaderMode}
                                    symbol={reader.symbol}
                                    isOn={reader.isActive}
                                    state={reader.siteControlsStatus}
                                    enabled={reader.canToggle}
                                    onToggle={() => source.reader?.toggle()}
                                />
                            </div>
                        {/if}
                        <div class="site-control-card rows">
                            {#if nav.zoom}
                                <SiteControlRow title={SiteControlLabel.zoom.text} symbol="textformat.size">
                                    {#snippet trailing()}
                                        <div class="zoom" role="group" aria-label={SiteControlLabel.pageZoom.text}>
                                            <button
                                                type="button"
                                                class="quiet-button"
                                                disabled={!nav.zoom?.canZoomOut}
                                                aria-label={BrowserCommand.zoomOut.title}
                                                onclick={() =>
                                                    model.actions.command(BrowserCommand.zoomOut, content.target)}
                                                {@attach CommandTooltip.of(() => ({
                                                    command: BrowserCommand.zoomOut,
                                                    showsKeys: model.keysActHere(BrowserCommand.zoomOut),
                                                }))}
                                            >
                                                <SymbolIcon name="minus" role={glyphs.compactControl} />
                                            </button>
                                            <button
                                                type="button"
                                                class="quiet-button zoom-value"
                                                disabled={!nav.zoom?.canReset}
                                                aria-label={BrowserCommand.actualSize.title}
                                                {...{ "aria-description": `${nav.zoom?.percentage}%` }}
                                                onclick={() =>
                                                    model.actions.command(BrowserCommand.actualSize, content.target)}
                                                {@attach CommandTooltip.of(() => ({
                                                    command: BrowserCommand.actualSize,
                                                    showsKeys: model.keysActHere(BrowserCommand.actualSize),
                                                }))}
                                            >
                                                {nav.zoom?.percentage}%
                                            </button>
                                            <button
                                                type="button"
                                                class="quiet-button"
                                                disabled={!nav.zoom?.canZoomIn}
                                                aria-label={BrowserCommand.zoomIn.title}
                                                onclick={() =>
                                                    model.actions.command(BrowserCommand.zoomIn, content.target)}
                                                {@attach CommandTooltip.of(() => ({
                                                    command: BrowserCommand.zoomIn,
                                                    showsKeys: model.keysActHere(BrowserCommand.zoomIn),
                                                }))}
                                            >
                                                <SymbolIcon name="plus" role={glyphs.compactControl} />
                                            </button>
                                        </div>
                                    {/snippet}
                                </SiteControlRow>
                            {/if}
                            {#each nav.rootPages as link (link.title)}
                                <SiteControlRow
                                    title={link.title.text}
                                    symbol={link.symbol}
                                    value={link.value}
                                    page={link.title.name}
                                    onClick={() => model.open(link)}
                                />
                            {/each}
                        </div>
                    </div>
                </div>
            {/if}
        </div>
    </div>

    {#snippet moreActions()}
        <SiteControlActionsPage {model} {content} />
    {/snippet}

    {#snippet connection()}
        {@const connection = content.connection}
        <div class="site-control-card site-security">
            <span class={["site-security-label", connection.tone?.name ?? "quiet"]}>
                <SymbolIcon name={connection.symbol} role={glyphs.row} />
                {connection.title}
            </span>
            {#if connection.originName}
                <span class="site-security-origin">{connection.originName}</span>
            {/if}
            {#if connection.reviewTitle}
                <SiteControlRow
                    title={connection.reviewTitle}
                    symbol="checkmark.seal"
                    onClick={() => model.actions.review()}
                />
            {/if}
            {#if connection.detail}<span class="site-security-detail">
                    {connection.detail}
                </span>{/if}
        </div>
    {/snippet}

    {#snippet extensionsPage()}
        <SiteExtensionsList
            session={source.session}
            menus={source.menus}
            space={source.space}
            pageId={content.target.pageId}
            pageKey={model.extensionPageKey}
            prepared={source.popover.preparedExtensions}
            install={model.extensionInstall}
            onRun={(run) => model.actions.runExtension(run)}
            onManage={() => model.actions.manage()}
        />
    {/snippet}

    {#snippet blockingPage()}
        {#if nav.blocking}
            {@const blocking = nav.blocking}
            {#if content.blocking}
                {@const reading = content.blocking}
                <section class="site-control-section">
                    <div class="site-control-card rows">
                        <SiteBlocking detail={blocking.detail} {reading} onToggle={() => model.toggleBlocking()} />
                    </div>
                    {#if nav.space}<p class="site-control-footnote">
                            {SiteControlLabel.blockingInSpace.text.replace("%@", nav.space.name)}
                        </p>{/if}
                </section>
            {/if}
            <div class="site-control-card rows">
                {#each blocking.actions as action (action.action)}
                    <SiteControlRow
                        title={action.title}
                        symbol={action.symbol}
                        command={action.action.command}
                        keysActHere={model.keysActHere(action.action.command)}
                        inactive={!action.isAvailable}
                        onClick={() => model.actions.press(action, content.target)}
                    />
                {/each}
                <SiteControlRow
                    title={SiteControlLabel.blockingLevel.text}
                    symbol="shield"
                    value={blocking.level}
                    onClick={() => model.actions.blockingSettings()}
                />
            </div>
        {/if}
    {/snippet}

    {#snippet permissions()}
        <Permissions panel={model} rows={content.permissions} />
    {/snippet}

    {#snippet siteData()}
        <div class="site-control-card rows">
            {#each content.dataActions as row (row.request.category.name)}
                <SiteControlRow
                    title={row.title}
                    symbol={row.symbol ?? "externaldrive"}
                    subtitle={row.subtitle?.text}
                    onClick={() => void model.actions.clear(row)}
                />
            {/each}
        </div>
    {/snippet}

    {#snippet downloads()}
        {#if nav.downloads.recent.length}
            {@const title = SiteControlLabel.inSpace.text.replace("%@", nav.downloads.spaceName)}
            <section class="site-control-section" aria-label={title}>
                <h3 class="site-control-caps">{title}</h3>
                <div class="site-control-card rows">
                    {#each nav.downloads.recent as download (download.id)}
                        <SiteControlRow
                            title={download.filename}
                            symbol={download.phase.symbol ?? "doc"}
                            subtitle={download.phase.title}
                            value={download.percentage === null ? null : `${download.percentage}%`}
                        />
                    {/each}
                </div>
            </section>
        {/if}
        <div class="site-control-card rows">
            <SiteControlRow
                title={SiteControlLabel.showAllDownloads.text}
                symbol="arrow.down.circle"
                command={BrowserCommand.showDownloads}
                onClick={() => model.actions.command(BrowserCommand.showDownloads, content.target, true)}
            />
        </div>
    {/snippet}
{/if}

<style>
    .page-header,
    .connection-link,
    .space-chip,
    .zoom {
        display: flex;
        align-items: center;
        gap: var(--crest-space-extraSmall);
    }

    /* SiteControlsHeader: the page's icon on a card, its site leading in the
       display face, and the Space chip; as far from the cards as the cards
       stand from the edge. */
    .identity {
        display: flex;
        align-items: center;
        gap: var(--crest-space-medium);
        min-height: var(--crest-layout-site-controls-icon);
        margin-block-end: calc(var(--crest-space-large) - var(--site-control-gap));
    }

    .identity-icon {
        display: grid;
        flex: none;
        place-items: center;
        width: var(--crest-layout-site-controls-icon);
        height: var(--crest-layout-site-controls-icon);
        color: var(--prompt-ink-secondary);
    }

    .quiet-button {
        display: grid;
        place-items: center;
        min-width: var(--crest-layout-site-controls-chip-height);
        min-height: var(--crest-layout-site-controls-chip-height);
        border-radius: var(--site-control-row-radius);
        background: var(--site-tile);
    }

    .site-control-header,
    .page-title {
        display: grid;
        flex: 1;
        gap: var(--crest-space-extraExtraSmall);
        min-width: 0;
    }

    .page-title h2 {
        margin: 0;
        text-align: center;
        font: var(--crest-type-display-section);
    }

    .page-title .site-control-host {
        text-align: center;
    }

    .connection-link {
        min-width: 0;
        align-self: flex-start;
        max-width: 100%;
        color: var(--prompt-ink-secondary);
        border-radius: var(--crest-radius-compact);
    }

    .connection-link .site-control-title {
        color: var(--prompt-ink);
    }

    .connection-link :global(.danger) {
        color: var(--site-danger);
    }

    /* SiteControlsSpaceChip: a capsule on the card fill. */
    .space-chip {
        flex-shrink: 0;
        max-width: 42%;
        min-height: var(--crest-layout-site-controls-chip-height);
        padding-inline: calc(var(--crest-space-small) - var(--crest-space-extraExtraSmall))
            calc(var(--crest-space-small) + 1px);
        border-radius: calc(var(--crest-layout-site-controls-chip-height) / 2);
        background: var(--site-tile);
        font: var(--crest-type-note);
        font-weight: 600;
    }

    .space-chip > span {
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
    }

    /* SiteControlsPageToggles: two to a row, the same gap apart as every card. */
    .toggles {
        display: grid;
        grid-template-columns: repeat(2, minmax(0, 1fr));
        gap: var(--site-control-gap);
    }

    .edit,
    .zoom-value {
        padding-inline: var(--crest-space-extraSmall);
        font: var(--crest-type-note);
    }

    button.quiet-button:hover:enabled,
    button.space-chip:hover {
        background: linear-gradient(var(--site-tile-hover), var(--site-tile-hover)), var(--site-tile);
    }

    .connection-link:hover {
        background: var(--site-tile-hover);
    }

    button.quiet-button:disabled {
        opacity: var(--crest-opacity-disabled);
    }
</style>

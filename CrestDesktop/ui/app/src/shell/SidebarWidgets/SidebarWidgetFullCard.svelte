<script lang="ts">
    import { untrack } from "svelte";

    import {
        DesignLayout,
        SidebarWidgetAction as Actions,
        type SidebarWidgetAction,
        type SidebarWidgetCard,
    } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import AppIcon from "../AppIcon.svelte";
    import ProgressRing from "../DownloadsPanel/ProgressRing.svelte";
    import type { SidebarWidgetsModel } from "./SidebarWidgetsModel.svelte";

    /**
     * What a widget's full card holds, on the deck's surface or in the flyout
     * of its small form, as the Mac's `BrowserSidebarWidgetCardContent`.
     */
    let { model, card }: { model: SidebarWidgetsModel; card: SidebarWidgetCard } = $props();

    const measureTransport = untrack(() => model.measureTransport());
</script>

<div
    class="widget-card"
    style:--widget-artwork="{DesignLayout.sidebarWidgetArtwork.points}px"
    style:--widget-favicon="{DesignLayout.sidebarWidgetFavicon.points}px"
    style:--widget-control="{DesignLayout.sidebarWidgetControl.points}px"
    style:--widget-hit-target="{DesignLayout.sidebarPointerTarget}px"
    style:--widget-playback="{DesignLayout.sidebarWidgetPlayback.points}px"
>
    {#snippet iconButton(action: SidebarWidgetAction, placement: string, label = action.accessibilityLabel)}
        <button
            type="button"
            class={["widget-icon chrome-button", placement, action.isProminent && "prominent"]}
            aria-label={label}
            onclick={() => model.perform(card, action)}
            {@attach CommandTooltip.of(() => ({ title: action.help }))}
        >
            <SymbolIcon name={action.symbol} role={glyphs.compactControl} />
        </button>
    {/snippet}
    {#if card.corner && !card.update}
        {@render iconButton(card.corner, "corner")}
    {/if}
    {#if card.media}
        {@const media = card.media}
        <button
            class="widget-title owner"
            type="button"
            aria-label={media.ownerLabel}
            onclick={() => model.perform(card, Actions.showTab)}
            {@attach CommandTooltip.of(() => ({ title: Actions.showTab.title }))}
        >
            {media.ownerTitle}
        </button>
        <button
            class="media-identity"
            type="button"
            aria-label={media.mediaLabel}
            onclick={() => model.perform(card, Actions.showTab)}
            {@attach CommandTooltip.of(() => ({ title: Actions.showTab.title }))}
        >
            <span class="media-artwork" aria-hidden="true">
                {#if model.artworkUrl}
                    <img src={model.artworkUrl} alt="" />
                {:else}
                    <SymbolIcon name="music.note" role={glyphs.toolbar} />
                {/if}
            </span>
            <span class="widget-identity">
                <span class="media-title">{media.title}</span>
                {#if media.detail}<span class="media-detail">{media.detail}</span>{/if}
            </span>
        </button>
        <div class="media-transport" {@attach measureTransport}>
            {#if model.showsTransportCorners}
                <button
                    type="button"
                    class="chrome-button widget-icon favicon"
                    aria-label={media.mediaLabel}
                    onclick={() => model.perform(card, Actions.showTab)}
                    {@attach CommandTooltip.of(() => ({ title: Actions.showTab.title }))}
                >
                    {#if model.favicon(media)}
                        <img src={model.favicon(media)} alt="" />
                    {:else}
                        <SymbolIcon name={Actions.showTab.symbol} role={glyphs.compactControl} />
                    {/if}
                </button>
            {/if}
            <div class="media-playback">
                {#each model.transportButtons(media) as action (action.isProminent || action.name)}
                    {@render iconButton(action, "transport")}
                {/each}
            </div>
            {#if model.showsTransportCorners && media.mute}
                {@render iconButton(media.mute, "volume")}
            {/if}
        </div>
    {/if}
    {#if card.update}
        {@const update = card.update}
        {@const primary = update.actions.find((action) => action.isProminent)}
        <div class="update-card">
            <div class:has-close={card.corner !== null} class="update-header">
                <span class="update-badge" aria-hidden="true">
                    <AppIcon size={DesignLayout.sidebarWidgetBadge.points} />
                </span>
                <div class="widget-identity">
                    <span class="widget-title">{update.title}</span>
                    {#if update.versionLine}<span class="update-detail">{update.versionLine}</span>{/if}
                    {#if update.releaseNotes}
                        {@const notes = update.releaseNotes}
                        <button
                            type="button"
                            class="update-release-notes"
                            aria-label={notes.accessibilityLabel}
                            onclick={() => model.perform(card, notes)}
                            {@attach CommandTooltip.of(() => ({ title: notes.help }))}
                        >
                            {notes.title}
                        </button>
                    {/if}
                </div>
            </div>
            {#if update.progress !== null}
                <progress class="update-progress" aria-label={update.status} max="1" value={update.progress}></progress>
            {:else if update.isWorking}
                <div class="update-activity" role="status">
                    <ProgressRing value={null} size={12} />
                    <span class="update-detail">{update.status}</span>
                </div>
            {/if}
            {#if update.message}<span class="update-detail update-message">{update.message}</span>{/if}
            {#if update.actions.length}
                <div class="update-actions">
                    {#each update.actions as action (action.name)}
                        <button
                            type="button"
                            class={["crest-capsule-button", action === primary ? "primary" : "secondary"]}
                            aria-label={action.accessibilityLabel}
                            onclick={() => model.perform(card, action)}
                            {@attach CommandTooltip.of(() => ({ title: action.help }))}
                        >
                            <SymbolIcon name={action.symbol} role={glyphs.compactControl} />
                            <span>{action.title}</span>
                        </button>
                    {/each}
                </div>
            {/if}
            {#if card.corner}
                {@render iconButton(card.corner, "update-corner")}
            {/if}
        </div>
    {/if}
</div>

<style>
    .widget-card {
        display: flex;
        position: relative;
        flex-direction: column;
        gap: var(--crest-space-extraSmall);
        min-inline-size: 0;
        padding: var(--crest-space-medium);
    }

    .widget-icon.chrome-button {
        inline-size: var(--widget-hit-target);
        block-size: var(--widget-hit-target);
        min-inline-size: var(--widget-hit-target);
        padding: 0;
    }

    .widget-icon.prominent {
        inline-size: var(--widget-playback);
        block-size: var(--widget-playback);
        border-radius: 50%;
        background: color-mix(in srgb, currentColor calc(var(--crest-opacity-chrome-surface) * 100%), transparent);
    }

    .corner {
        position: absolute;
        inset-block-start: var(--crest-space-extraSmall);
        inset-inline-end: var(--crest-space-extraSmall);
        z-index: 1;
    }

    .owner,
    .media-identity {
        appearance: none;
        color: inherit;
        border: 0;
        background: transparent;
        min-inline-size: 0;
        text-align: start;
        cursor: pointer;
    }

    .widget-title,
    .media-title,
    .media-detail,
    .update-detail {
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
    }

    .widget-title {
        font: var(--crest-type-control-title);
        font-weight: 600;
    }

    .owner {
        min-block-size: var(--widget-control);
        margin-block-start: calc(-1 * var(--crest-space-extraSmall));
        padding-inline: 0 calc(var(--widget-control) + var(--crest-space-extraSmall) + var(--chevron-room, 0px));
        padding-block: 0;
    }

    .media-identity,
    .update-header {
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
    }

    .media-identity {
        padding: 0;
        border-radius: var(--crest-radius-compact);
    }

    .media-identity:hover,
    .owner:hover {
        background: color-mix(in srgb, currentColor calc(var(--crest-opacity-hover) * 100%), transparent);
    }

    .media-identity:active,
    .owner:active {
        background: color-mix(in srgb, currentColor calc(var(--crest-opacity-selection) * 100%), transparent);
    }

    .widget-identity {
        display: grid;
        gap: var(--crest-space-extraExtraSmall);
        min-inline-size: 0;
    }

    .media-artwork {
        display: grid;
        flex: none;
        place-items: center;
        inline-size: var(--widget-artwork);
        block-size: var(--widget-artwork);
        overflow: hidden;
        border-radius: var(--crest-radius-compact);
        background: color-mix(in srgb, currentColor calc(var(--crest-opacity-chrome-surface) * 100%), transparent);
    }

    .media-artwork img,
    .favicon img {
        display: block;
        width: 100%;
        height: 100%;
        object-fit: contain;
    }

    .favicon img {
        inline-size: var(--widget-favicon);
        block-size: var(--widget-favicon);
        border-radius: var(--crest-radius-compact);
    }

    .media-title {
        display: -webkit-box;
        -webkit-box-orient: vertical;
        -webkit-line-clamp: 2;
        line-clamp: 2;
        white-space: normal;
        overflow-wrap: anywhere;
        font: var(--crest-type-metadata);
        font-weight: 600;
    }

    .media-detail {
        color: var(--crest-secondary-ink);
        font: var(--crest-type-compact-metadata);
    }

    .media-transport {
        display: grid;
        grid-template-columns: 1fr auto 1fr;
        align-items: center;
    }

    /* From left to right whichever way the interface reads. */
    .media-playback {
        grid-column: 2;
        display: flex;
        direction: ltr;
        align-items: center;
        gap: var(--crest-space-small);
    }

    .volume {
        grid-column: 3;
        justify-self: end;
    }

    .update-card {
        position: relative;
        display: flex;
        flex-direction: column;
        gap: calc(var(--crest-space-small) + var(--crest-space-extraExtraSmall));
    }

    .update-header {
        align-items: start;
    }

    .update-header {
        padding-inline-end: var(--chevron-room, 0px);
    }

    .update-header.has-close {
        padding-inline-end: calc(var(--widget-hit-target) + var(--crest-space-extraSmall) + var(--chevron-room, 0px));
    }

    .widget-icon.update-corner {
        position: absolute;
        inset-block-start: 0;
        inset-inline-end: 0;
        border-radius: 50%;
        color: var(--crest-secondary-ink);
    }

    .update-badge {
        flex: none;
    }

    .update-detail {
        font: var(--crest-type-metadata);
        color: var(--crest-secondary-ink);
    }

    .update-message {
        display: -webkit-box;
        -webkit-box-orient: vertical;
        -webkit-line-clamp: 2;
        line-clamp: 2;
        white-space: normal;
        overflow-wrap: anywhere;
    }

    .update-release-notes {
        justify-self: start;
        padding: 0;
        border-radius: var(--crest-radius-compact);
        color: var(--crest-accent-text);
        font: var(--crest-type-metadata);
        font-weight: 500;
        text-align: start;
    }

    .update-release-notes:hover {
        text-decoration: underline;
    }

    .update-release-notes:active {
        opacity: var(--crest-opacity-disabled-control);
    }

    .update-progress {
        display: block;
        inline-size: 100%;
        block-size: 4px;
        appearance: none;
    }

    .update-progress::-webkit-progress-bar {
        border-radius: 100vmax;
        overflow: hidden;
        background: color-mix(in srgb, currentColor calc(var(--crest-opacity-chrome-surface) * 100%), transparent);
    }

    .update-progress::-webkit-progress-value {
        border-radius: inherit;
        background: var(--crest-accent);
    }

    .update-activity {
        --download-progress-ink: var(--crest-accent);
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
    }

    .update-actions {
        display: grid;
        grid-template-columns: repeat(auto-fit, minmax(min(100%, 6.5rem), 1fr));
        gap: var(--crest-space-small);
    }

    .update-actions > button {
        min-inline-size: 0;
        min-block-size: 28px;
        padding: var(--crest-space-extraExtraSmall) var(--crest-space-medium);
        gap: var(--crest-space-extraSmall);
        font: var(--crest-type-compact-button-title);
        overflow-wrap: anywhere;
    }

    @media (forced-colors: active) {
        .update-progress {
            appearance: auto;
        }

        .update-release-notes {
            color: LinkText;
        }
    }

    @media (forced-colors: active) {
        .media-artwork {
            border-color: ButtonText;
        }
    }
</style>

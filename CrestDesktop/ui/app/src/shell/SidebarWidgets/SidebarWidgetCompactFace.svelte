<script lang="ts">
    import { DesignSpacing, SidebarWidgetAction, type SidebarWidgetCard, WidgetLook } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import AppIcon from "../AppIcon.svelte";
    import ChromeButton from "../ChromeButton.svelte";
    import type { SidebarWidgetsModel } from "./SidebarWidgetsModel.svelte";

    /**
     * A widget's compact face, as the Mac's `BrowserSidebarWidgetCompactFace`:
     * a field-tall row of its artwork and title, with the player's controls and
     * a chevron to its full card over the title's end while the pointer or the
     * keyboard is on it. An update keeps the step it waits on in view.
     */
    let { model, card }: { model: SidebarWidgetsModel; card: SidebarWidgetCard } = $props();

    const media = $derived(card.media);
    const step = $derived(card.update?.mainAction);
    const title = $derived(media?.title ?? card.update?.title ?? "");
</script>

<div class="compact-face" class:has-choices={model.hasChoices} style:--compact-height="{WidgetLook.compact.points}px">
    <button
        class="compact-identity"
        type="button"
        aria-label={media?.mediaLabel ?? title}
        onclick={() => model.perform(card, SidebarWidgetAction.showTab)}
        {@attach CommandTooltip.of(() => ({ title }))}
    >
        <span class="compact-artwork" class:empty={media && !model.artworkUrl} aria-hidden="true">
            {#if !media}
                <AppIcon size={WidgetLook.compact.points - 2 * DesignSpacing.extraSmall.points} />
            {:else if model.artworkUrl}
                <img src={model.artworkUrl} alt="" />
            {:else}
                <SymbolIcon name="music.note" role={glyphs.toolbar} />
            {/if}
        </span>
        <span class="compact-titles">
            <span class="compact-title">{title}</span>
            {#if media}<span class="compact-detail">{media.ownerTitle}</span>{/if}
        </span>
    </button>
    {#if step}
        <button
            type="button"
            class="crest-capsule-button primary compact-step"
            aria-label={step.accessibilityLabel}
            onclick={() => model.perform(card, step)}
            {@attach CommandTooltip.of(() => ({ title: step.help }))}
        >
            {step.title}
        </button>
    {/if}
    <div class="compact-controls">
        {#if media}
            <div class="compact-transport">
                {#each media.transport as action (action.isProminent || action.name)}
                    <span class:track-step={!action.isProminent}>
                        <ChromeButton
                            symbol={action.symbol}
                            label={action.accessibilityLabel}
                            onClick={() => model.perform(card, action)}
                        />
                    </span>
                {/each}
            </div>
        {/if}
        <span {@attach model.keepFocus()}>
            <ChromeButton
                symbol={WidgetLook.full.chevronSymbol}
                label={WidgetLook.full.title}
                onClick={(_, event) => model.choose(WidgetLook.full, event)}
            />
        </span>
    </div>
</div>

<style>
    .compact-face {
        display: flex;
        align-items: center;
        block-size: calc(var(--compact-height) - 2 * var(--crest-layout-hairline));
        min-inline-size: 0;
        padding-inline-end: var(--crest-space-extraSmall);
        container: compact-face / inline-size;
    }

    /* The dots of the other widgets stand over the face's trailing edge. */
    .compact-face.has-choices {
        padding-inline-end: calc(var(--widget-control) - var(--crest-space-small));
    }

    .compact-identity {
        appearance: none;
        display: flex;
        flex: 1;
        align-items: center;
        gap: var(--crest-space-small);
        min-inline-size: 0;
        block-size: 100%;
        padding: 0;
        padding-inline-start: var(--crest-space-extraSmall);
        border: 0;
        border-radius: inherit;
        background: transparent;
        color: inherit;
        text-align: start;
        cursor: pointer;
    }

    .compact-artwork {
        --compact-artwork: calc(var(--compact-height) - 2 * var(--crest-space-extraSmall));
        display: grid;
        flex: none;
        place-items: center;
        inline-size: var(--compact-artwork);
        block-size: var(--compact-artwork);
        overflow: hidden;
        border-radius: 6px;
    }

    .compact-artwork.empty {
        background: color-mix(in srgb, currentColor calc(var(--crest-opacity-chrome-surface) * 100%), transparent);
    }

    .compact-artwork img {
        display: block;
        inline-size: 100%;
        block-size: 100%;
        object-fit: cover;
    }

    .compact-titles {
        display: grid;
        min-inline-size: 0;
    }

    .compact-title,
    .compact-detail {
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
    }

    .compact-title {
        font: var(--crest-type-note);
        font-weight: 500;
    }

    .compact-detail {
        color: var(--crest-secondary-ink);
        font: var(--crest-type-compact-metadata);
    }

    .compact-step {
        flex: none;
        min-block-size: 24px;
        margin-inline: var(--crest-space-small) var(--crest-space-extraSmall);
        padding: 0 var(--crest-space-medium);
        font: var(--crest-type-compact-button-title);
    }

    /* They take no room until they show, and the keyboard still reaches them. */
    .compact-controls {
        display: flex;
        flex: none;
        gap: var(--crest-space-small);
        inline-size: 0;
        overflow: hidden;
        opacity: 0;
        transition: opacity var(--crest-control-state-motion);
    }

    .compact-face:is(:hover, :has(:global(:focus-visible))) > .compact-controls {
        inline-size: auto;
        margin-inline-start: var(--crest-space-small);
        opacity: 1;
    }

    /* From left to right whichever way the interface reads. */
    .compact-transport {
        display: flex;
        direction: ltr;
    }

    /* As on a full card with no room for them, play or pause stands alone, clear of the artwork. */
    @container compact-face (width < 180px) {
        .track-step {
            display: none;
        }
    }

    /* A finger can't ask for them. */
    @media (hover: none) {
        .compact-controls {
            inline-size: auto;
            margin-inline-start: var(--crest-space-small);
            opacity: 1;
        }
    }

    @media (forced-colors: active) {
        .compact-artwork {
            border: var(--crest-layout-hairline) solid ButtonText;
        }
    }
</style>

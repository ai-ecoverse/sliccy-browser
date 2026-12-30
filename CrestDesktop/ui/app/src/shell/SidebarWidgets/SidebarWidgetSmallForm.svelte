<script lang="ts">
    import { untrack } from "svelte";

    import { DesignLayout, DesignSpacing, type LayoutForm, SidebarWidgetAction } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import ChromeButton from "../ChromeButton.svelte";
    import { PieceFlyout } from "../Layout/PieceFlyout.svelte";
    import Popover from "../pickers/Popover.svelte";
    import SidebarWidgetFullCard from "./SidebarWidgetFullCard.svelte";
    import { SidebarWidgetsModel } from "./SidebarWidgetsModel.svelte";

    /**
     * The front widget where a side is too narrow for its card, or across a
     * bar, as the Mac's `BrowserLayoutWidgetPiece`: what plays as a field with
     * its artwork, title and play or pause across a bar, and anything else as a
     * button that opens the widget's card in a flyout.
     */
    let { session, form }: { session: Session; form: LayoutForm } = $props();

    const model = new SidebarWidgetsModel(untrack(() => session));
    const flyout = new PieceFlyout();
    const card = $derived(model.selected);
    const media = $derived(card?.media);
</script>

{#snippet artwork(symbol: string)}
    {#if model.artworkUrl}
        <img class="small-artwork" src={model.artworkUrl} alt="" />
    {:else}
        <SymbolIcon name={symbol} role={glyphs.toolbar} />
    {/if}
{/snippet}

{#if card && media && form.isAcross}
    <div class="widget-field layout-material" role="group" aria-label={card.kind.title}>
        <button
            type="button"
            class="field-identity"
            aria-label={media.mediaLabel}
            onclick={() => model.perform(card, SidebarWidgetAction.showTab)}
            {@attach CommandTooltip.of(() => ({ title: media.ownerTitle }))}
        >
            <span class="field-artwork" aria-hidden="true">{@render artwork("music.note")}</span>
            <span class="field-title">{media.shortTitle}</span>
        </button>
        {#each media.transport.filter((action) => action.isProminent) as action (action.isProminent)}
            <ChromeButton
                symbol={action.symbol}
                label={action.accessibilityLabel}
                onClick={() => model.perform(card, action)}
            />
        {/each}
    </div>
{:else if card}
    <button
        type="button"
        class="chrome-button widget-cell"
        aria-label={card.kind.title}
        aria-haspopup="dialog"
        aria-expanded={flyout.anchor !== null}
        onclick={(event) => flyout.toggle(event.currentTarget)}
        {@attach CommandTooltip.of(() => ({ title: card.kind.title }))}
    >
        {@render artwork(card.kind.symbol)}
        {#if card.update}<span class="cell-dot" aria-hidden="true"></span>{/if}
    </button>
    {#if flyout.anchor}
        <Popover
            anchor={flyout.anchor}
            label={card.kind.cardLabel}
            edge={form.isRail ? "trailing" : "bottom"}
            ignore={flyout.button}
            onClose={() => flyout.close()}
        >
            <div
                class="flyout-card"
                style:inline-size="{DesignLayout.sidebarIdealWidth.points - 2 * DesignSpacing.small.points}px"
                {@attach flyout.contents()}
            >
                <SidebarWidgetFullCard {model} {card} />
            </div>
        </Popover>
    {/if}
{/if}

<style>
    .widget-field {
        display: flex;
        align-items: center;
        min-inline-size: 0;
        block-size: var(--crest-layout-address-field-height);
        padding-inline: var(--crest-space-extraSmall) var(--crest-space-extraExtraSmall);
        border-radius: var(--sidebar-layer-radius);
        background: var(--field);
        color: var(--fg);
    }

    .field-identity {
        appearance: none;
        display: flex;
        flex: 1;
        align-items: center;
        gap: var(--crest-space-small);
        min-inline-size: 0;
        block-size: 100%;
        padding: 0;
        border: 0;
        background: transparent;
        color: inherit;
        text-align: start;
        cursor: pointer;
    }

    .field-artwork {
        display: grid;
        flex: none;
        place-items: center;
        inline-size: var(--crest-sidebar-pointer-target);
        block-size: var(--crest-sidebar-pointer-target);
    }

    .field-title {
        overflow: hidden;
        font: var(--crest-type-note);
        font-weight: 500;
        text-overflow: ellipsis;
        white-space: nowrap;
    }

    .small-artwork {
        display: block;
        inline-size: 100%;
        block-size: 100%;
        border-radius: 6px;
        object-fit: cover;
    }

    /* As wide as any button, in the middle of the room a bar gives the piece. */
    .chrome-button.widget-cell {
        flex: none;
        margin-inline: auto;
        padding: var(--crest-space-extraSmall);
    }

    .cell-dot {
        position: absolute;
        inset-block-start: 0;
        inset-inline-end: 0;
        inline-size: 7px;
        block-size: 7px;
        border-radius: 50%;
        background: var(--crest-accent);
    }

    /* The card stands on the flyout, so its buttons take the flyout's ink, not the Space's. */
    .flyout-card {
        --fg: var(--prompt-ink);
        --fg-secondary: var(--prompt-ink-secondary);
        max-inline-size: 100%;
    }
</style>

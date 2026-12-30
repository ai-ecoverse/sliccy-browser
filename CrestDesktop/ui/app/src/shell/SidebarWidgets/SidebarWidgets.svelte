<script lang="ts">
    import { untrack } from "svelte";

    import { DesignLayout, WidgetLook } from "@crest/contracts";

    import type { Session } from "../../Session";
    import ChromeButton from "../ChromeButton.svelte";
    import SidebarWidgetCompactFace from "./SidebarWidgetCompactFace.svelte";
    import SidebarWidgetFullCard from "./SidebarWidgetFullCard.svelte";
    import { SidebarWidgetsModel } from "./SidebarWidgetsModel.svelte";

    let { session }: { session: Session } = $props();
    const model = new SidebarWidgetsModel(untrack(() => session));
    const input = model.attachInput();
    const selected = $derived(model.selected);
</script>

{#if selected}
    <div
        class="sidebar-widget-deck"
        role="group"
        aria-label={model.deckLabel}
        transition:SidebarWidgetsModel.presence
        {@attach input}
        style:--widget-control="{DesignLayout.sidebarWidgetControl.points}px"
        style:--widget-hit-target="{DesignLayout.sidebarPointerTarget}px"
        style:--widget-peek="{DesignLayout.sidebarWidgetPeek.points}px"
        style:--widget-dot="{DesignLayout.sidebarWidgetDot.points}px"
        style:--widget-peek-count={model.undercards.length}
    >
        {#each model.undercards as card, index (card.id)}
            <div
                class="widget-back widget-surface"
                aria-hidden="true"
                style:--widget-depth={model.undercards.length - index}
            ></div>
        {/each}
        {#key `${model.look.name} ${selected.id}`}
            <div
                class={["widget-face widget-surface", !model.look.showsCards && "compact"]}
                class:has-corner={selected.corner !== null}
                class:has-update={selected.update !== null}
                role="group"
                aria-label={selected.kind.cardLabel}
                in:SidebarWidgetsModel.cardTransition
            >
                {#if model.look.showsCards}
                    <span class="look-chevron" {@attach model.keepFocus()}>
                        <ChromeButton
                            symbol={WidgetLook.compact.chevronSymbol}
                            label={WidgetLook.compact.title}
                            onClick={(_, event) => model.choose(WidgetLook.compact, event)}
                        />
                    </span>
                    <SidebarWidgetFullCard {model} card={selected} />
                {:else}
                    <SidebarWidgetCompactFace {model} card={selected} />
                {/if}
            </div>
        {/key}
        {#if model.hasChoices}
            <div class="widget-stepper" role="group" aria-label={model.stepperLabel}>
                {#each model.cards as card, index (card.id)}
                    <button
                        type="button"
                        class="widget-step"
                        aria-label={model.stepLabel(card, index)}
                        aria-pressed={selected.id === card.id}
                        onclick={() => model.select(card)}
                    >
                        <span></span>
                    </button>
                {/each}
            </div>
        {/if}
    </div>
{/if}

<style>
    .sidebar-widget-deck {
        position: relative;
        flex: none;
        padding-block-end: calc(var(--widget-peek) * var(--widget-peek-count));
        margin-block-end: var(--crest-space-extraSmall);
        isolation: isolate;
    }

    .widget-surface {
        border: var(--crest-layout-hairline) solid var(--crest-divider);
        border-radius: var(--sidebar-layer-radius, var(--crest-sidebar-radius-default));
        background: var(--window-material-fill, var(--crest-flyout));
        color: var(--crest-display-ink);
        box-shadow: var(--crest-elevation-control), var(--crest-elevation-card);
    }

    .widget-face {
        --fg: var(--crest-display-ink);
        --fg-secondary: var(--crest-secondary-ink);
        --surface: color-mix(in srgb, var(--fg) calc(var(--crest-opacity-hover) * 100%), transparent);
        position: relative;
        min-inline-size: 0;
    }

    /* As tall as a layout field, with its own corners, as the Mac's compact face. */
    .widget-face.compact {
        border-radius: 10px;
    }

    /* The chevron to the compact face waits for the pointer or the keyboard, beside the card's Hide. */
    .look-chevron {
        --chevron-inset: var(--crest-space-extraSmall);
        position: absolute;
        inset-block-start: var(--chevron-inset);
        inset-inline-end: calc(var(--chevron-inset) + var(--chevron-hide, 0px));
        z-index: 1;
        opacity: 0;
        transition: opacity var(--crest-control-state-motion);
    }

    .has-corner > .look-chevron {
        --chevron-hide: var(--widget-hit-target);
    }

    .has-update > .look-chevron {
        --chevron-inset: var(--crest-space-medium);
    }

    .widget-face:is(:hover, :has(:global(:focus-visible))) {
        --chevron-room: var(--widget-hit-target);

        & > .look-chevron {
            opacity: 1;
        }
    }

    .widget-back {
        position: absolute;
        inset: calc(var(--widget-peek) * var(--widget-depth)) calc(var(--crest-space-extraSmall) * var(--widget-depth))
            calc(var(--widget-peek) * (var(--widget-peek-count) - var(--widget-depth)));
        pointer-events: none;
    }

    .widget-stepper {
        position: absolute;
        inset-inline-end: calc(-1 * var(--crest-space-small));
        inset-block: 0;
        display: flex;
        flex-direction: column;
        justify-content: safe center;
        max-block-size: 100%;
        overflow: auto;
    }

    .widget-step {
        appearance: none;
        display: grid;
        place-items: center;
        inline-size: var(--widget-control);
        min-block-size: calc(var(--widget-control) / 2);
        padding: 0;
        border: 0;
        background: transparent;
        color: inherit;
        cursor: pointer;
    }

    .widget-step > span {
        inline-size: var(--widget-dot);
        block-size: var(--widget-dot);
        border-radius: 50%;
        background: currentColor;
        opacity: var(--crest-opacity-disabled);
    }

    .widget-step[aria-pressed="true"] > span,
    .widget-step:hover > span {
        opacity: 1;
    }

    @media (forced-colors: active) {
        .widget-surface {
            border-color: ButtonText;
        }

        .widget-step > span {
            border: var(--crest-layout-hairline) solid ButtonText;
        }

        .widget-step[aria-pressed="true"] > span {
            background: Highlight;
            border-color: Highlight;
            forced-color-adjust: none;
        }
    }
</style>

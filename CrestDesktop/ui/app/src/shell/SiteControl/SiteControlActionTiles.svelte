<script lang="ts">
    import { type SiteControlActionReading, SiteControlLabel, type SiteControlTarget } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { SiteControlPanelModel } from "./SiteControlPanelModel.svelte";

    let { model, target }: { model: SiteControlPanelModel; target: SiteControlTarget } = $props();
    const strip = $derived(model.strip);
    const drag = $derived(strip.drag);
    const carried = $derived(drag.carried);
</script>

<!-- The Mac's SiteControlsActionTile: only the action's symbol, since the
     person chose it, with its title and keys as the pointer's help. -->
{#snippet face(item: SiteControlActionReading)}
    <SymbolIcon name={item.symbol} role={glyphs.paletteIntent} />
{/snippet}

<div class={["action-strip", drag.glides && "glides"]} data-site-strip>
    {#each strip.slots as item, index (item?.action ?? index)}
        {@const name =
            item && !model.editing ? item.title : SiteControlLabel.selectSlot.text.replace("%@", String(index + 1))}
        <button
            type="button"
            class={["site-control-action", "tile", item && drag.hides(index) && "away"]}
            style:translate={drag.shift(index)}
            aria-label={model.editing && item ? `${name}, ${item.title}` : name}
            aria-pressed={model.editing
                ? strip.selectedSlot === index
                : item?.action.onWhileTabIs
                  ? item.isOn
                  : undefined}
            aria-disabled={model.editing ? index > (model.content?.actions.length ?? 0) : !item?.isAvailable}
            data-site-slot
            onpointerdown={(event) => item && strip.begin(event, item, index)}
            onkeydown={(event) => strip.keyDown(event, item, index)}
            oncontextmenu={(event) => item && model.openSlotMenu(event, index, item, target)}
            onclick={(event) => model.activateSlot(event, index, item, target)}
            {@attach CommandTooltip.of(() => ({
                command: item?.action.command,
                title: item?.title ?? name,
                showsKeys: !model.editing && model.keysActHere(item?.action.command),
            }))}
        >
            {#if model.editing}<span class="rank" aria-hidden="true">{index + 1}</span>{/if}
            {#if item}
                {@render face(item)}
            {:else}
                <SymbolIcon name="plus" role={glyphs.row} />
            {/if}
        </button>
    {/each}
</div>

{#if carried}
    <div
        class="site-control-action tile lift"
        aria-hidden="true"
        style:width={`${carried.frame.width}px`}
        style:translate={`${carried.frame.x}px ${carried.frame.y}px`}
    >
        {@render face(carried.press.item)}
    </div>
{/if}

<style>
    .action-strip {
        display: flex;
        gap: var(--site-control-gap);
    }

    .tile {
        position: relative;
        height: var(--crest-layout-site-controls-action-height);
        font: var(--crest-type-metadata);
        touch-action: none;
    }

    .tile[aria-pressed="true"] {
        box-shadow: inset 0 0 0 var(--crest-layout-hairline) currentColor;
        color: var(--site-accent);
    }

    .tile[aria-disabled="true"] {
        opacity: var(--crest-opacity-disabled);
    }

    .tile.away {
        opacity: 0;
    }

    .glides > .tile {
        transition:
            translate var(--crest-drag-source-duration) var(--crest-drag-source-easing),
            background 100ms ease-in-out;
    }

    @media (prefers-reduced-motion: reduce) {
        .glides > .tile {
            transition: background 100ms ease-in-out;
        }
    }

    .rank {
        position: absolute;
        inset-inline-start: calc(var(--crest-space-small) - 1px);
        inset-block-start: calc(var(--crest-space-extraSmall) + 1px);
        font: var(--crest-type-badge);
        font-variant-numeric: tabular-nums;
    }

    @media (forced-colors: active) {
        .tile[aria-pressed="true"] {
            outline: var(--crest-layout-hairline) solid Highlight;
            outline-offset: calc(-1 * var(--crest-layout-hairline));
        }
    }

    .lift {
        position: absolute;
        inset: 0 auto auto 0;
        z-index: 2;
        pointer-events: none;
        box-shadow: var(--crest-elevation-panel);
        background: var(--prompt-surface);
    }
</style>

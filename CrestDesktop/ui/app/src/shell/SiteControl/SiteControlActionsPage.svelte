<script lang="ts">
    import { SiteControlLabel, type SiteControlsContent } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../../SymbolIcon.svelte";
    import SiteControlActionTiles from "./SiteControlActionTiles.svelte";
    import type { SiteControlPanelModel } from "./SiteControlPanelModel.svelte";
    import SiteControlRow from "./SiteControlRow.svelte";

    let { model, content }: { model: SiteControlPanelModel; content: SiteControlsContent } = $props();
    const strip = $derived(model.strip);
    const sections = $derived(
        model.editing ? content.navigation.actionList.editor : content.navigation.actionList.more,
    );
</script>

{#if model.editing}
    <div class="site-control-section">
        <SiteControlActionTiles {model} target={content.target} />
        <p class="site-control-footnote">{SiteControlLabel.editActionsHint.text}</p>
    </div>
{/if}
<div class="site-control-scroll">
    {#each sections as section (section.group)}
        <section class="site-control-section" aria-label={section.group.title}>
            <h3 class="site-control-caps">{section.group.title}</h3>
            <div class="site-control-card rows">
                {#each section.actions as item (item.action)}
                    {#if model.editing}
                        {@const rank = strip.rank(item.action)}
                        <div class="choice">
                            <button
                                type="button"
                                class="site-control-row choice-row"
                                aria-label={strip.choiceName(item, rank)}
                                onpointerdown={(event) => strip.begin(event, item)}
                                onclick={(event) => strip.replace(item.action, event)}
                            >
                                <SymbolIcon name={item.symbol} role={glyphs.row} />
                                <span>{item.title}</span>
                                {#if rank}<span aria-hidden="true">{rank}</span>{:else}
                                    <SymbolIcon name="plus" role={glyphs.badge} />
                                {/if}
                            </button>
                            {#if rank && strip.canRemove}
                                <button
                                    type="button"
                                    class="remove"
                                    aria-label={SiteControlLabel.removeAction.text.replace("%@", item.title)}
                                    onclick={() => strip.remove(item.action)}
                                >
                                    <SymbolIcon name="minus.circle" role={glyphs.row} />
                                </button>
                            {/if}
                        </div>
                    {:else}
                        <SiteControlRow
                            title={item.title}
                            symbol={item.symbol}
                            command={item.action.command}
                            keysActHere={model.keysActHere(item.action.command)}
                            inactive={!item.isAvailable}
                            onClick={() => model.actions.press(item, content.target)}
                        />
                    {/if}
                {/each}
            </div>
        </section>
    {/each}
    {#if model.editing}
        <section class="site-control-section">
            <div class="site-control-card rows">
                <SiteControlRow
                    title={SiteControlLabel.resetActions.text}
                    symbol="arrow.uturn.backward"
                    onClick={() => strip.reset()}
                />
            </div>
            <p class="site-control-footnote">{SiteControlLabel.savedOnDevice.text}</p>
        </section>
    {/if}
</div>

<style>
    .choice {
        display: flex;
    }

    .choice-row {
        flex: 1;
        touch-action: none;
    }

    .choice-row span:first-of-type {
        flex: 1;
    }

    .remove {
        display: grid;
        place-items: center;
        min-width: var(--crest-layout-site-controls-row-height);
        border-radius: var(--site-control-row-radius);
    }

    .remove:hover {
        background: var(--site-tile-hover);
    }
</style>

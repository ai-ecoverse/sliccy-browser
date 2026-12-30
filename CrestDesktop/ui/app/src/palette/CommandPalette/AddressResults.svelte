<script lang="ts">
    import { AddressEdit } from "../AddressEdit.svelte";
    import type { PaletteMorph } from "../PaletteMorph.svelte";
    import { PaletteListView, type PaletteProps } from "./PaletteListView";
    import PaletteScrim from "./PaletteScrim.svelte";
    import ProviderChips from "./ProviderChips.svelte";
    import ResultList from "./ResultList.svelte";

    /** Only the chips and rows float over the page. The top field keeps its native editor. */
    let { edit, morph, bindings, tabs }: Omit<PaletteProps, "model"> & { edit: AddressEdit; morph: PaletteMorph } =
        $props();
    const { model, list } = $derived(edit);
    const { grow, collapse } = AddressEdit;
    const drop = $derived(morph.drop);
    /** The list keeps the field's width, so a narrow one gives its rows' ends to their names. */
    const narrow = $derived(!!drop && drop.width < PaletteListView.metrics.minimumInlineWidth);
</script>

<div class="palette-layer dropping address-results" {@attach edit.placement(morph)}>
    <PaletteScrim opensOverPages dismiss={() => edit.dismiss()} />
    {#if drop && edit.showsResults && !edit.closing}
        <div
            class={["palette-card", "dropping", narrow && "narrow"]}
            style:left="{drop.left}px"
            style:top="{drop.top}px"
            style:width="{drop.width}px"
            style:--address-radius={drop.radius}
            in:grow={edit}
            out:collapse={edit}
            onoutroend={() => edit.resultsHidden(morph)}
        >
            <div class="palette-glass" aria-hidden="true"></div>
            <div class="palette-reveal">
                {#if model.chips.length > 0}
                    <ProviderChips {model} />
                {/if}
                {#if model.rows.length > 0}
                    <ResultList {model} {bindings} {tabs} {list} size={edit.size(drop.results)} />
                {/if}
            </div>
        </div>
    {/if}
</div>

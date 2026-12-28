<script lang="ts">
    import type { Snippet } from "svelte";
    import { untrack } from "svelte";

    import type { LayoutEdgePlacement, LayoutItem, LayoutPiece } from "@crest/contracts";

    import { LayoutItems } from "./LayoutItems";
    import LayoutItemView from "./LayoutItemView.svelte";
    import type { LayoutPieces } from "./LayoutPieces.svelte";
    import { LayoutSideLines } from "./LayoutSideLines.svelte";

    /**
     * Items down a side in the lines the core stands them in: each across the
     * side, or side by side over its columns, as the Mac's
     * `BrowserLayoutLineFit`. A Space's page draws the Space's `own` pieces.
     */
    let {
        items,
        side,
        pieces,
        own,
    }: {
        items: readonly LayoutItem[];
        side: LayoutEdgePlacement;
        pieces: LayoutPieces;
        own?: Snippet<[LayoutPiece]>;
    } = $props();

    const lines = new LayoutSideLines(
        untrack(() => pieces.session),
        {
            get items() {
                return items;
            },
            get side() {
                return side;
            },
        },
    );
</script>

{#snippet standing(item: LayoutItem)}
    {@const piece = own ? LayoutItems.ownOfSpace(item) : null}
    {#if own && piece}
        {@render own(piece)}
    {:else}
        <LayoutItemView {item} form={side.form} {pieces} />
    {/if}
{/snippet}

{#each lines.current as line (line.id)}
    {#if line.isWhole}
        {#each line.spots as { item } (item.id)}{@render standing(item)}{/each}
    {:else}
        <div
            class="side-line"
            style:--line-columns={side.grid.count}
            style:--line-gap="{side.grid.gap}px"
            style:--piece-weight={line.weight}
        >
            {#each line.spots as { item, start, columns } (item.id)}
                <div class="side-spot" style:grid-column="{start} / span {columns}">{@render standing(item)}</div>
            {/each}
        </div>
    {/if}
{/each}

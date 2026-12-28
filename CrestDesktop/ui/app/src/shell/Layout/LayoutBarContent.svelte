<script lang="ts">
    import { type LayoutEdgePlacement, LayoutForm } from "@crest/contracts";

    import { LayoutItems } from "./LayoutItems";
    import type { LayoutPieces } from "./LayoutPieces.svelte";
    import LayoutPieceView from "./LayoutPieceView.svelte";
    import LayoutRowView from "./LayoutRowView.svelte";

    /** What a bar holds: its rows, between the pieces at its ends that take both of them. */
    let { bar, pieces }: { bar: LayoutEdgePlacement; pieces: LayoutPieces } = $props();

    const { leading, body, trailing } = $derived(bar.parts);
</script>

{#each LayoutItems.pieces(leading) as piece (piece.id)}
    <LayoutPieceView {piece} form={LayoutForm.row} {pieces} />
{/each}
<div class="layout-bar-rows">
    {#each LayoutItems.rows(body) as row (row.id)}
        <LayoutRowView {row} {pieces} />
    {/each}
</div>
{#each LayoutItems.pieces(trailing) as piece (piece.id)}
    <LayoutPieceView {piece} form={LayoutForm.row} {pieces} />
{/each}

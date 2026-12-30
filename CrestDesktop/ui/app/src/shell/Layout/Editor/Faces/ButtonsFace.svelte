<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";
    import PlaceFace from "./PlaceFace.svelte";

    /** A button, a group's few side by side as a carried piece shows them, or the place an empty group keeps for its first. */
    let { piece, contents }: LayoutFaceProps = $props();

    const cells = $derived(piece.actions?.cells ?? []);
</script>

{#if cells.some((cell) => cell.command)}
    <span class="layout-face-line">
        {#each cells as cell (cell.id)}
            {#if cell.command}<SymbolIcon name={contents.symbol(cell.command)} size={17} />{/if}
        {/each}
    </span>
{:else}
    <PlaceFace symbol="plus" />
{/if}

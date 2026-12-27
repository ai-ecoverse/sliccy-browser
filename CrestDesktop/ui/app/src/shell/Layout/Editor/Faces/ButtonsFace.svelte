<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** A button, or a group's few side by side, as the tray and a carried piece show them. */
    let { piece, contents }: LayoutFaceProps = $props();

    const cells = $derived(piece.actions?.cells ?? []);
</script>

<span class="layout-face-line">
    {#each cells as cell (cell.id)}
        {#if cell.command}<SymbolIcon name={contents.symbol(cell.command)} size={17} />{/if}
    {:else}
        <SymbolIcon name={piece.kind.symbol} size={17} />
    {/each}
</span>

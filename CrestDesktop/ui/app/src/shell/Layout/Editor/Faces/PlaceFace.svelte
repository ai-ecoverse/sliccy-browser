<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";

    /** A place nothing fills yet, outlined in dashes, as the Mac's `BrowserPinnedTabPlace`. */
    let { symbol }: { symbol?: string } = $props();
</script>

<span class="layout-face-place">
    {#if symbol}<SymbolIcon name={symbol} size={14} />{/if}
</span>

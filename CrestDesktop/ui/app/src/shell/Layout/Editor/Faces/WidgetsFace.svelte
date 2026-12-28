<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** Where the widget deck shows once a widget has something to. */
    let { piece, form }: LayoutFaceProps = $props();
</script>

<span class="layout-face-card">
    <SymbolIcon name={piece.kind.symbol} size={15} />
    {#if !form.isRail}<span class="layout-face-text">{piece.kind.title}</span>{/if}
</span>

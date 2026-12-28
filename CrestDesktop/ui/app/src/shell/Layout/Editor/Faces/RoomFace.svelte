<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** Room that pushes the pieces beside it apart, seen only while the layout is edited. */
    let { piece }: LayoutFaceProps = $props();
</script>

<span class="layout-face-room"><SymbolIcon name={piece.kind.symbol} size={13} /></span>

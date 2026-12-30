<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import CrestMark from "../../../CrestMark.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The mark that opens the window's application menu, with its arrow where there is room for one. */
    let { form }: LayoutFaceProps = $props();
</script>

<span class="layout-face-line app-menu">
    <CrestMark size={18} />
    {#if !form.isRail}<SymbolIcon name="chevron.down" size={9} strokeWidth={2.25} class="app-menu-chevron" />{/if}
</span>

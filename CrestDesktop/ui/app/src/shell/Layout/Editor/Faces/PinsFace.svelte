<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import TabIcon from "../../../Sidebar/TabIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The Space's pinned tabs as tiles, or one empty tile where it pins none. */
    let { piece, form, contents }: LayoutFaceProps = $props();

    const appearance = $derived(contents.session.appearance.current);
</script>

<span
    class={["layout-face-pins", form.name, appearance.pinsFillRow && "stretch"]}
    style:gap="{appearance.pinSpacing}px"
>
    {#each contents.pins as tab (tab.id)}
        <span class="layout-face-tile">
            <TabIcon session={contents.session} {tab} pageId={contents.pageOf(tab)} size={18} />
        </span>
    {:else}
        <span class="layout-face-tile"><SymbolIcon name={piece.kind.symbol} size={15} /></span>
    {/each}
</span>

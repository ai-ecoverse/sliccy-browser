<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import TabIcon from "../../../Sidebar/TabIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The Space's open tabs: rows down a side, icons down a rail, and chips along a bar. */
    let { form, contents }: LayoutFaceProps = $props();
</script>

<span class={["layout-face-tabs", form.name]}>
    {#each contents.tabs as tab (tab.id)}
        <span class={["layout-face-tab", tab.id === contents.shownTabId && "shown"]}>
            <TabIcon session={contents.session} {tab} pageId={contents.pageOf(tab)} />
            {#if !form.isRail}<span class="layout-face-text">{tab.displayTitle}</span>{/if}
        </span>
    {/each}
    <span class="layout-face-tab"><SymbolIcon name="plus" size={14} /></span>
</span>

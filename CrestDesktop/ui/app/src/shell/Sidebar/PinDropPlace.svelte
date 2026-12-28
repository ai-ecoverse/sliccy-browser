<script lang="ts">
    import { type LayoutForm, SidebarChromeLabel } from "@crest/contracts";

    import SymbolIcon from "../../SymbolIcon.svelte";

    /**
     * Where a Space with no pins takes a carried tab to pin it, in pinned tabs
     * that stand apart from the rest, as the Mac's BrowserPinnedTabsDropZone: three
     * cells long across a bar, one cell with a pin in it down a rail.
     */
    let { form }: { form: LayoutForm } = $props();

    const label = $derived(form.isAcross ? SidebarChromeLabel.dropPinsInBar : SidebarChromeLabel.dropPinsInSide);
</script>

<div class={["pin-drop-place", form.isAcross && "across"]} aria-hidden="true">
    {#if form.isRail}
        <SymbolIcon name="pin" size={13} />
    {:else}
        <span>{label.text}</span>
    {/if}
</div>

<style>
    .pin-drop-place {
        grid-column: 1 / -1;
        box-sizing: border-box;
        display: flex;
        align-items: center;
        justify-content: center;
        height: max(var(--crest-sidebar-pin-minimum), calc(var(--crest-sidebar-pin-height) * var(--tab-scale, 1)));
        padding-inline: var(--crest-space-small);
        border-radius: var(--crest-radius-compact);
        background: rgb(var(--primary-rgb) / var(--crest-opacity-drop-slot));
        color: var(--fg-secondary);
        font-size: 11px;
        white-space: nowrap;
    }

    .pin-drop-place.across {
        width: 120px;
        height: 30px;
    }
</style>

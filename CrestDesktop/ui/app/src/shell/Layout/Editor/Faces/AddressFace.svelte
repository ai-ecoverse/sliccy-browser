<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The address field, with the shown page's site and the buttons the field holds at each end. */
    let { piece, form, contents }: LayoutFaceProps = $props();

    const leading = $derived((piece.holds ?? []).filter((button) => button.leads));
    const trailing = $derived((piece.holds ?? []).filter((button) => !button.leads));
</script>

<span class={["layout-face-field", form.isRail && "rail"]}>
    {#if form.isRail}
        <SymbolIcon name="magnifyingglass" size={15} />
    {:else}
        {#each leading as button (button.id)}<span class="layout-face-held"></span>{/each}
        {#if leading.length === 0}<SymbolIcon name="magnifyingglass" size={13} />{/if}
        <span class="layout-face-text">{contents.address?.domain ?? contents.addressPrompt}</span>
        {#each trailing as button (button.id)}<span class="layout-face-held"></span>{/each}
    {/if}
</span>

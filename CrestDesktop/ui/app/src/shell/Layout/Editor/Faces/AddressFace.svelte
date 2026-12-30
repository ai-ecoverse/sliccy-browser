<script lang="ts">
    import type { LayoutHeldButton } from "@crest/contracts";

    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The address field as the window draws it, with room at each end for the buttons it holds, or its button down a rail. */
    let { piece, form, contents }: LayoutFaceProps = $props();

    const held = $derived(piece.holds ?? []);
</script>

<!-- The canvas draws a placed field's buttons where they stand; a carried one shows them here. -->
{#snippet end(button: LayoutHeldButton)}
    <span class="layout-face-held"><SymbolIcon name={contents.symbol(button.command)} size={16} /></span>
{/snippet}

{#if form.isRail}
    <span class="layout-face-button"><SymbolIcon name="magnifyingglass" size={16} /></span>
{:else}
    <span class="address-field">
        {#each held.filter((button) => button.leads) as button (button.id)}{@render end(button)}{/each}
        <span class="address-summary">
            <span class={["address-domain", !contents.address && "placeholder"]}>
                {contents.address?.domain ?? contents.addressPrompt}
            </span>
        </span>
        {#each held.filter((button) => !button.leads) as button (button.id)}{@render end(button)}{/each}
    </span>
{/if}

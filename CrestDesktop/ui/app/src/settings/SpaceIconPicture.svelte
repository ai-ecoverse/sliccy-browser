<script lang="ts">
    import SymbolIcon from "../SymbolIcon.svelte";
    import { type SpaceIconCard, SpaceIconDisplayCards } from "./SpaceIconDisplayCards";

    /** The foot of a sidebar with the Space switcher as `card` shows it, in a card of Settings › Appearance. */
    let { card }: { card: SpaceIconCard } = $props();
</script>

<span class="settings-preview-face">
    <span class="settings-preview-window">
        <span class="preview-tab-list">
            {#each SpaceIconDisplayCards.sampleTabs as tab (tab[1])}
                <span class="preview-tab"><span>{tab[0]}</span> {tab[1]}</span>
            {/each}
        </span>
        <span class="preview-switcher">
            {#if card.showsDots}<span>{SpaceIconDisplayCards.sampleDots}</span>
            {:else}
                <SymbolIcon name="macbook.and.iphone" size={14} /><i></i><i></i><i></i>
            {/if}
        </span>
    </span>
</span>

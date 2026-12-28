<script lang="ts" generics="Card extends AppearanceCard">
    import type { SettingsRow } from "@crest/contracts";

    import type { AppearanceCard, AppearanceCards } from "./AppearanceCards";

    /**
     * An Appearance choice the core leaves to the platform as window previews
     * (`SettingsSurface.windowLayout`, `SettingsSurface.spaceIconDisplay`),
     * one card for each option, as the Mac's `CrestPreviewButton` rows.
     */
    let { row, cards }: { row: SettingsRow; cards: AppearanceCards<Card> } = $props();

    const Picture = $derived(cards.picture);
</script>

<div class="settings-layout-choices" role="radiogroup" aria-label={row.title}>
    {#each cards.cards as card, index (card.title)}
        <button
            type="button"
            role="radio"
            aria-checked={card.isChosen}
            title={card.note}
            tabindex={cards.takesTab(index) ? 0 : -1}
            onclick={() => cards.choose(card)}
            onkeydown={cards.keys(index)}
        >
            <span class="settings-choice-picture" aria-hidden="true"><Picture {card} /></span>
            {card.title}
        </button>
    {/each}
</div>

<script lang="ts">
    import { untrack } from "svelte";

    import { ArtworkEditorLabel, CrestChargeKind, CrestStudioStep } from "@crest/contracts";

    import { EmojiPicker, Popover } from "../../shell/pickers";
    import { SpaceCrestIcon } from "../../spaces/SpaceIdentity";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { Row, Segmented } from "../controls";
    import type { SpaceAppearanceModel } from "../SpaceAppearance/SpaceAppearanceModel.svelte";
    import ChoiceTile from "./ChoiceTile.svelte";
    import { CrestEmblemModel } from "./CrestEmblemModel.svelte";
    import type { CrestStudioModel } from "./CrestStudioModel.svelte";
    import MenuRow from "./MenuRow.svelte";
    import SymbolPicker from "./SymbolPicker.svelte";

    let { editor, studio }: { editor: SpaceAppearanceModel; studio: CrestStudioModel } = $props();

    const model = new CrestEmblemModel(
        untrack(() => editor),
        untrack(() => studio),
    );
    const searchId = $props.id();
</script>

<div class="crest-emblem">
    <MenuRow
        title={ArtworkEditorLabel.source.text}
        value={model.sourceName}
        choices={CrestEmblemModel.sources}
        onChange={(name) => model.chooseSource(name)}
        onReset={model.canResetSource ? () => model.resetSource() : null}
    />
    {#if model.showsHeraldry}
        <div class="crest-emblem-body">
            <label class="crest-emblem-search-title" for={searchId}>{ArtworkEditorLabel.findEmblem.text}</label>
            <span class="settings-text-field">
                <SymbolIcon name="magnifyingglass" size={13} class="crest-emblem-search-glyph" />
                <input id={searchId} placeholder={ArtworkEditorLabel.findEmblem.text} bind:value={model.search} />
            </span>
            {#if model.hasEmblems}
                <div class="forge-gallery crest-emblem-grid">
                    {#each model.shown as tile (tile.name)}
                        <ChoiceTile title={tile.title} selected={tile.isWorn} onChoose={() => studio.choose(tile.edit)}>
                            <SpaceCrestIcon
                                branding={tile.preview.look}
                                paint={tile.preview.paint}
                                size={CrestEmblemModel.crestSize}
                            />
                        </ChoiceTile>
                    {/each}
                </div>
            {:else}
                <p class="crest-emblem-caption">{ArtworkEditorLabel.noMatchingEmblems.text}</p>
            {/if}
            {#if model.canExpand}
                <button type="button" class="crest-emblem-more" onclick={() => model.toggleGallery()}>
                    {model.expansionTitle}
                </button>
            {/if}
        </div>
    {/if}
    {#if model.showsSymbols}
        <div class="crest-emblem-body">
            <SymbolPicker inline current={model.systemSymbol} onChoose={(name) => model.pickSymbol(name)} />
        </div>
    {/if}
    {#if model.showsEmoji}
        <div class="crest-emblem-body">
            <button
                type="button"
                class="forge-artwork-button"
                aria-label={ArtworkEditorLabel.chooseEmoji.text}
                {...{ "aria-description": model.emojiText }}
                onclick={(event) => model.openEmoji(event)}
            >
                <span class="forge-artwork"><span class="forge-artwork-emoji">{model.emojiText}</span></span>
                <span class="forge-artwork-text">
                    <span class="forge-artwork-title">{CrestChargeKind.emoji.title}</span>
                    <span class="forge-artwork-detail">{ArtworkEditorLabel.changeEmoji.text}</span>
                </span>
                <SymbolIcon name="chevron.right" size={11} strokeWidth={2.5} />
            </button>
            {#each model.emojiPopovers as shown (shown.step)}
                <Popover anchor={shown.anchor} label={CrestStudioStep.emblem.title} onClose={() => model.closeEmoji()}>
                    <EmojiPicker
                        title={CrestStudioStep.emblem.title}
                        current={model.emojiText}
                        resetTitle={null}
                        onChoose={(chosen) => model.pickEmoji(chosen)}
                        onReset={() => model.closeEmoji()}
                    />
                </Popover>
            {/each}
        </div>
    {/if}
    {#if model.showsMonogram}
        <Row title={ArtworkEditorLabel.letters.text}>
            <span class="settings-text-field crest-monogram-field">
                <input
                    aria-label={ArtworkEditorLabel.letters.text}
                    placeholder={ArtworkEditorLabel.monogramPrompt.text}
                    value={model.letters}
                    maxlength={2}
                    oninput={(event) => model.typeLetters(event)}
                />
            </span>
        </Row>
        <Row title={ArtworkEditorLabel.letterStyle.text}>
            <Segmented
                label={ArtworkEditorLabel.letterStyle.text}
                value={model.letterStyle}
                choices={CrestEmblemModel.letterStyles}
                onChange={(style) => model.chooseStyle(style)}
            />
        </Row>
    {/if}
    {#if model.showsArrangement}
        <MenuRow
            title={ArtworkEditorLabel.arrangement.text}
            value={model.arrangement}
            choices={model.arrangements}
            onChange={(name) => model.chooseArrangement(name)}
            onReset={model.canResetArrangement ? () => model.resetArrangement() : null}
        />
    {/if}
</div>

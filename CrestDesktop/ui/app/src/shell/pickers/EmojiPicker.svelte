<script lang="ts">
    import { untrack } from "svelte";

    import { CrestChargeKind, PickerLabel } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { EmojiPickerModel, type EmojiPickerProps } from "./EmojiPickerModel.svelte";
    import { PopoverModel } from "./PopoverModel.svelte";

    const props: EmojiPickerProps = $props();
    const model = new EmojiPickerModel(untrack(() => props));
</script>

<div class="emoji-picker">
    <div class="picker-header">
        <span class="picker-title">{props.title}</span>
        {#if props.resetTitle}
            <button
                type="button"
                class="picker-reset"
                aria-label={props.resetTitle}
                transition:Presence.transition={PopoverModel.resetPresence}
                onclick={() => model.reset()}
                {@attach CommandTooltip.of(() => ({ title: props.resetTitle ?? undefined }))}
            >
                <SymbolIcon name="trash" role={glyphs.menu} />
            </button>
        {/if}
    </div>
    <input
        bind:this={model.field}
        class="emoji-field"
        aria-label={CrestChargeKind.emoji.title}
        placeholder={PickerLabel.emojiPrompt.text}
        defaultValue={model.value}
        oninput={(event) => model.type(event.currentTarget.value)}
    />
    <div class="emoji-grid">
        {#each EmojiPickerModel.common as emoji (emoji)}
            <button
                type="button"
                class={["emoji-choice", model.isChosen(emoji) && "chosen"]}
                aria-label={emoji}
                onclick={() => model.choose(emoji)}
            >
                {emoji}
            </button>
        {/each}
    </div>
</div>

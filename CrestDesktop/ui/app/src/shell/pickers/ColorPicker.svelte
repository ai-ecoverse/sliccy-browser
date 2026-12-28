<script lang="ts">
    import { untrack } from "svelte";

    import { PickerLabel } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import { BrandColorStyle } from "../../appearance/BrandColorStyle";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { RovingFocus } from "../RovingFocus";
    import { ColorPickerModel, type ColorPickerProps } from "./ColorPickerModel";
    import { PopoverModel } from "./PopoverModel.svelte";

    const props: ColorPickerProps = $props();
    const model = new ColorPickerModel(untrack(() => props));
</script>

<div class="color-picker">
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
    <div class="color-swatches" role="radiogroup" aria-label={props.title} {@attach RovingFocus.swatches.attach()}>
        {#each ColorPickerModel.choices as choice (choice.title)}
            {@const chosen = model.isChosen(choice.color)}
            <button
                type="button"
                role="radio"
                aria-checked={chosen}
                aria-label={choice.title}
                class={["color-swatch", chosen && "chosen"]}
                onclick={() => model.choose(choice.color)}
                {@attach CommandTooltip.of(() => ({ title: choice.title }))}
            >
                <span style:background={BrandColorStyle.css(choice.color)}></span>
            </button>
        {/each}
    </div>
    <div class="picker-divider"></div>
    <label class="custom-color">
        <span>{PickerLabel.customColor.text}</span>
        <input type="color" value={model.hex} oninput={(event) => model.chooseHex(event.currentTarget.value)} />
    </label>
</div>

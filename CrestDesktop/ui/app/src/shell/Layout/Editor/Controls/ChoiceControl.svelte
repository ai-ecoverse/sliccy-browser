<script lang="ts">
    import type { LayoutChoiceControl } from "@crest/contracts";

    import { Segmented } from "../../../../settings/controls";
    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";
    import NumberSlider from "./NumberSlider.svelte";

    /** A few values of a setting, one chosen, with a slider under them where the choice is also an amount. */
    let { setting, control, editor }: LayoutControlProps<LayoutChoiceControl> = $props();

    const { amount, beside, options, readout } = $derived(control);
    const value = $derived(options.findIndex((option) => option.isSelected));
</script>

<LayoutSettingSection
    title={setting.title}
    note={beside ? `Of the room left beside ${beside.title}.` : setting.note}
    readout={readout ?? (amount && `${Math.round(amount.value * 100)}%`)}
>
    <Segmented
        {value}
        label={setting.title}
        choices={options.map((option, index) => ({ value: index, label: option.title }))}
        onChange={(index) => void editor.make(options[index]?.choose ?? [])}
    />
    {#if amount}<NumberSlider control={amount} {editor} />{/if}
</LayoutSettingSection>

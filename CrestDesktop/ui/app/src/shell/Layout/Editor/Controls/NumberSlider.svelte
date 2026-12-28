<script lang="ts">
    import { type LayoutNumberControl, SetAppearanceNumber } from "@crest/contracts";

    import type { LayoutEditorSession } from "../LayoutEditorSession.svelte";

    /** A slider over one of the device's own numbers. */
    let { control, editor }: { control: LayoutNumberControl; editor: LayoutEditorSession } = $props();

    const { number, value } = $derived(control);
    const filled = $derived(((value - number.minimum) / (number.maximum - number.minimum)) * 100);
</script>

<input
    type="range"
    class="settings-appearance-slider"
    aria-label={control.setting.title}
    style:--filled="{filled}%"
    min={number.minimum}
    max={number.maximum}
    step={number.step ?? "any"}
    {value}
    oninput={(event) => void editor.make([SetAppearanceNumber({ number, value: event.currentTarget.valueAsNumber })])}
/>

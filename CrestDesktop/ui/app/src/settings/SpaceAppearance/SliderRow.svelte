<script lang="ts">
    import { Row } from "../controls";
    import type { LookSlider } from "./LookSlider";
    import type { SpaceAppearanceModel } from "./SpaceAppearanceModel.svelte";

    /** CrestSettingSlider: the title, a reset once it differs from the starting look, a slider, and its readout. */
    let { editor, slider }: { editor: SpaceAppearanceModel; slider: LookSlider } = $props();

    const title = $derived(slider.number.title);
    const value = $derived(slider.value(editor.look));
    const defaultValue = $derived(slider.value(editor.defaults));
</script>

<Row {title} onReset={Math.abs(value - defaultValue) > 0.0001 ? () => editor.reset(slider) : null}>
    <!-- Every step of a drag shows, as `input` reports them; `change` would wait for the drag's end. -->
    <input
        type="range"
        class="forge-slider"
        min={0}
        max={1}
        step={0.01}
        {value}
        aria-label={title}
        oninput={(event) => editor.drag(slider, Number(event.currentTarget.value))}
        onpointerup={() => editor.endDrag()}
        onkeyup={() => editor.endDrag()}
        onfocusout={() => editor.endDrag()}
    />
    <span class="forge-readout">{slider.readout(value)}</span>
</Row>

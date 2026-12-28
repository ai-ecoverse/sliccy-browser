<script lang="ts">
    import type { LayoutNumberControl } from "@crest/contracts";

    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";
    import NumberSlider from "./NumberSlider.svelte";

    /** A setting that is a share of its standard size. */
    let { setting, control, editor }: LayoutControlProps<LayoutNumberControl> = $props();
</script>

<LayoutSettingSection title={setting.title} note={setting.note} readout="{Math.round(control.value * 100)}%">
    <NumberSlider {control} {editor} />
</LayoutSettingSection>

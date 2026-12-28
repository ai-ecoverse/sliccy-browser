<script lang="ts">
    import type { LayoutSwitchControl } from "@crest/contracts";

    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSwitch from "./LayoutSettingSwitch.svelte";

    /** A setting that is on or off. */
    let { setting, control, editor }: LayoutControlProps<LayoutSwitchControl> = $props();
</script>

<LayoutSettingSwitch
    title={setting.title}
    note={setting.note}
    isOn={control.isOn}
    onChange={() => void editor.make(control.toggle)}
/>

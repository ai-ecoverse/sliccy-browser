<script lang="ts">
    import type { BrowserCommand } from "@crest/contracts";
    import { motion as tokens } from "@crest/design";

    import { LayoutMotion } from "../../animation/LayoutMotion.svelte";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import { SettingsRowTitle } from "./SettingsRowTitle";

    let {
        id,
        command,
        checked,
        onChange,
        disabled,
        label,
        title,
        classes = "settings-switch",
        knobClass = "settings-switch-knob",
    }: {
        id?: string;
        checked: boolean;
        onChange: (checked: boolean) => void;
        disabled?: boolean;
        label?: string;
        /** The command that turns the same on and off, whose keys the switch's tooltip shows beside its label. */
        command?: BrowserCommand;
        title?: string;
        classes?: string;
        knobClass?: string;
    } = $props();

    const rowTitleId = SettingsRowTitle.current();
    let knob: HTMLSpanElement | undefined;
    const knobMotion = new LayoutMotion({ element: () => knob, track: () => checked, timing: () => tokens.collection });
</script>

<button
    {id}
    type="button"
    role="switch"
    aria-checked={checked}
    aria-label={label}
    aria-labelledby={label ? undefined : rowTitleId}
    {disabled}
    class={[classes, checked && "on"]}
    onclick={() => onChange(!checked)}
    {@attach ChromeButtonPress.surface}
    {@attach CommandTooltip.of(() => ({ command, title: title ?? (command && label) }))}
>
    <span bind:this={knob} class={knobClass}></span>
</button>

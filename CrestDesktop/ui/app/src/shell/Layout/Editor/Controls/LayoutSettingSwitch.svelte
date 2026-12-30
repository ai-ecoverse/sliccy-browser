<script lang="ts">
    import { Switch } from "../../../../settings/controls";

    /** A switch beside its name and what it does. */
    let {
        title,
        note,
        isOn,
        disabled = false,
        onChange,
    }: {
        title: string;
        note?: string | null;
        isOn: boolean;
        disabled?: boolean;
        onChange: (isOn: boolean) => void;
    } = $props();
</script>

<section class={["layout-setting-switch", disabled && "disabled"]}>
    <span>
        <b>{title}</b>
        {#if note}<span class="layout-note">{note}</span>{/if}
    </span>
    <Switch checked={isOn} label={title} {disabled} {onChange} />
</section>

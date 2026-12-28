<script lang="ts">
    import { Switch } from "../../../../settings/controls";

    /** A switch with its name, and what it does under it. */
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

<section class="layout-setting">
    <div class="layout-setting-switch">
        <h4>{title}</h4>
        <Switch checked={isOn} label={title} {disabled} {onChange} />
    </div>
    {#if note}<p class="layout-note">{note}</p>{/if}
</section>

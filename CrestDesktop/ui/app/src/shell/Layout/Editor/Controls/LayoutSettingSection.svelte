<script lang="ts">
    import type { Snippet } from "svelte";

    /** A titled part of the settings column, with its value beside the title where it has one, and what it does under it. */
    let {
        title,
        readout,
        note,
        children,
    }: { title: string; readout?: string | null; note?: string | null; children?: Snippet } = $props();
</script>

<section class="layout-setting">
    <h4>
        <span>{title}</span>{#if readout}<b>{readout}</b>{/if}
    </h4>
    {@render children?.()}
    {#if note}<p class="layout-note">{note}</p>{/if}
</section>

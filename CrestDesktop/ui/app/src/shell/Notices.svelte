<script lang="ts">
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../SymbolIcon.svelte";
    import type { NoticesModel } from "./NoticesModel.svelte";

    let { model }: { model: NoticesModel } = $props();
</script>

<div class="spoken-status" role="status">
    {#key model.announcementId}{model.announcement}{/key}
</div>
<div class="spoken-status" role="alert">
    {#key model.announcementId}{model.failure}{/key}
</div>
<div class="notices">
    {#each model.notices as shown (shown.id)}
        <div class="notice" {@attach (element) => model.attach(element, shown)}>
            <SymbolIcon name={shown.symbol} size={glyphs.toolbar.size} />
            <span aria-label={shown.accessibilityLabel}>{shown.message}</span>
            {#if shown.action}
                <button
                    type="button"
                    class="notice-action"
                    data-testid="notice-action"
                    onclick={() => model.perform(shown)}
                >
                    {shown.action.title}
                </button>
            {/if}
        </div>
    {/each}
</div>

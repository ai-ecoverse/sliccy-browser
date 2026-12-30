<script lang="ts">
    import { UtilitySurface } from "@crest/contracts";

    import SymbolIcon from "../SymbolIcon.svelte";
    import type { HistoryRowModel } from "./HistoryRowModel";
    import LibraryBadge from "./Library/LibraryBadge.svelte";

    /**
     * One visit's row in the sidebar's History list, drawing the core's
     * HistoryUtilityRow and opening its visit on activation.
     */
    let { model }: { model: HistoryRowModel } = $props();
</script>

<button
    class="utility-row"
    aria-label={model.row.accessibilityLabel}
    oncontextmenu={(event) => model.menu(event)}
    onclick={() => model.open()}
>
    <span class="utility-row-icon library-mark">
        <SymbolIcon name="globe" size={16} /><LibraryBadge surface={UtilitySurface.history} />
    </span>
    <span class="utility-row-text">
        <span class="utility-row-title">{model.row.title}</span>
        <span class="utility-row-subtitle">{model.row.subtitle}</span>
    </span>
    <span class="utility-row-trailing tertiary"><SymbolIcon name={model.row.trailingSymbol} size={13} /></span>
</button>

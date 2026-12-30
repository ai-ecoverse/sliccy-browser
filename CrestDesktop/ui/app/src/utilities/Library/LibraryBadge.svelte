<script lang="ts">
    import { type HistoryEntryState, UtilitySurface } from "@crest/contracts";

    import SymbolIcon from "../../SymbolIcon.svelte";

    /**
     * BrowserLibraryBadge: the marks on a Library icon saying which records it
     * stands for, each list's symbol on a small disc in the list's colour, an
     * archived page that is in History carrying both. Each mark is cut into the
     * icon under it and the mark before it, so it reads on any picture and on
     * every Space's colours. Only a view gathering the other lists shows them;
     * a view of one kind already says what its rows are.
     */
    let { surface, paired = null }: { surface: UtilitySurface; paired?: HistoryEntryState | null } = $props();

    /** A download's disc stands in for the list's circle. */
    const glyph = $derived(surface === UtilitySurface.downloads ? "arrow.down" : surface.symbol);
</script>

<span class="library-badges" aria-hidden="true">
    {#if paired}
        <span class="library-badge" data-kind={UtilitySurface.history.name}>
            <SymbolIcon name={UtilitySurface.history.symbol} size={8} strokeWidth={3} />
        </span>
    {/if}
    <span class="library-badge" data-kind={surface.name}>
        <SymbolIcon name={glyph} size={8} strokeWidth={3} />
    </span>
</span>

<script lang="ts">
    import { UtilitySurface } from "@crest/contracts";

    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { HistoryRowModel } from "../HistoryRowModel";
    import LibraryBadge from "./LibraryBadge.svelte";
    import LibraryTileLabel from "./LibraryTileLabel.svelte";

    /**
     * A visit as a Library tile, as the Mac's BrowserUtilityGridTile draws one:
     * the site's mark large on the card and small before its name, and its
     * site and when it was visited. It opens the visit.
     */
    let { model }: { model: HistoryRowModel } = $props();
</script>

<button
    type="button"
    class="chrome-button library-tile"
    aria-label={model.row.accessibilityLabel}
    oncontextmenu={(event) => model.menu(event)}
    onclick={() => model.open()}
    {@attach ChromeButtonPress.surface}
>
    <LibraryTileLabel title={model.row.title} subtitle={model.row.tileSubtitle}>
        {#snippet picture()}<span class="library-mark">
                <SymbolIcon name="globe" size={32} />
                <LibraryBadge surface={UtilitySurface.history} />
            </span>{/snippet}
        {#snippet badge()}
            <SymbolIcon name="globe" size={16} />
        {/snippet}
    </LibraryTileLabel>
</button>

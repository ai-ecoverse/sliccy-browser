<script lang="ts">
    import type { LibraryChip } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { LibraryFiltersModel } from "./LibraryFiltersModel.svelte";

    /**
     * BrowserLibraryFilterChip: one of a view's filters as a capsule in the
     * Space picker's well. Its title edits the filter and the round control in
     * its trailing curve removes it. The two never light together: the title's
     * surface covers the capsule while the pointer rests on the title, and the
     * remove control's circle alone, concentric with the capsule's end, while
     * it rests there.
     */
    let { model, chip }: { model: LibraryFiltersModel; chip: LibraryChip } = $props();
</script>

<span class="library-chip">
    <button
        type="button"
        class="chrome-button library-chip-title"
        onclick={(event) => model.open(event.currentTarget, chip)}
        {@attach ChromeButtonPress.surface}
        {@attach CommandTooltip.of(() => ({ title: model.title(chip) }))}
    >
        <SymbolIcon name={chip.field.symbol} size={12} /><span>{model.title(chip)}</span>
    </button>
    <button
        type="button"
        class="chrome-button library-chip-remove"
        aria-label={model.removeLabel(chip)}
        onclick={() => model.remove(chip)}
        {@attach ChromeButtonPress.surface}
        {@attach CommandTooltip.of(() => ({ title: LibraryFiltersModel.remove }))}
    >
        <SymbolIcon name="xmark" size={10} strokeWidth={2.5} />
    </button>
</span>

<style>
    .library-chip {
        position: relative;
        display: flex;
        max-width: 100%;
        min-width: 0;
        border-radius: 999px;
        background: var(--library-well);
    }

    .library-chip-title {
        display: flex;
        align-items: center;
        gap: 5px;
        width: auto;
        min-width: 0;
        height: var(--crest-sidebar-pointer-target);
        padding-inline: calc(var(--crest-space-small) + var(--crest-space-extraExtraSmall))
            var(--crest-sidebar-pointer-target);
        border-radius: inherit;
        font: inherit;
        white-space: nowrap;
    }

    /* The title's surface lights only while the pointer is on the title. */
    .library-chip:has(.library-chip-remove:hover) .library-chip-title::after {
        opacity: 0;
    }

    .library-chip-title > :global(svg) {
        flex: none;
        color: var(--fg-secondary);
    }

    .library-chip-title > span {
        min-width: 0;
        overflow: hidden;
        text-overflow: ellipsis;
    }

    /* The square at the capsule's end is the remove control's; its circle
       stands as far in from the capsule all round. */
    .library-chip-remove {
        position: absolute;
        inset-block: 0;
        inset-inline-end: 0;
        width: var(--crest-sidebar-pointer-target);
        height: auto;
        border-radius: 50%;
    }

    .library-chip-remove::after {
        inset: var(--crest-space-extraSmall);
    }
</style>

<script lang="ts">
    import { UtilitySurface } from "@crest/contracts";
    import { motion as tokens } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { LibraryCornerState } from "./LibraryCornerState.svelte";
    import LibraryFlyoutRow from "./LibraryFlyoutRow.svelte";
    import { LibraryText } from "./LibraryText";

    /**
     * The newest downloads, listed up from the Library button while the
     * pointer rests on it, as the Mac's BrowserSidebarLibraryFlyout, the
     * newest nearest the button. While the button piles up new files, those
     * files are the list's: they rise out of the pile into their rows, the
     * newest into the bottom row, which lies over the button, and the list
     * comes in around them; an Open Library row tops it, since the button
     * itself then opens the file. Otherwise the list stands just above the
     * button. From a bar along the window's top it hangs under the button instead. It is as wide as the sidebar's layers, its corners concentric
     * with its rows' highlights.
     */
    let { corner }: { corner: LibraryCornerState } = $props();
</script>

{#snippet openLibrary()}
    <button
        type="button"
        class="library-flyout-row"
        data-testid="library-flyout-open-library"
        onclick={() => corner.openLibrary()}
    >
        <span class="library-flyout-place library-flyout-symbol" aria-hidden="true">
            <SymbolIcon name="books.vertical" size={15} strokeWidth={2} />
        </span>
        <span class="library-flyout-title">{LibraryText.openLibrary}</span>
    </button>
{/snippet}

<div
    class="library-flyout"
    role="group"
    aria-label={UtilitySurface.downloads.title}
    style:top={corner.listTop === null ? null : `${corner.listTop}px`}
    style:bottom={corner.listBottom === null ? null : `${corner.listBottom}px`}
    style:left={corner.listLeft === null ? null : `${corner.listLeft}px`}
    style:right={corner.listLeft === null ? null : "auto"}
    style:width={corner.listWidth === null ? null : `${corner.listWidth}px`}
    {@attach (node) => corner.attachList(node)}
    onpointerenter={() => corner.flyout.pointerOnList(true)}
    onpointerleave={() => corner.flyout.pointerOnList(false)}
    transition:Presence.transition={{ pose: { opacity: 0 }, timing: tokens.utilityFanReveal }}
>
    {#if corner.hasPile && !corner.opensDown}{@render openLibrary()}{/if}
    {#each corner.rows as row (row.download.id)}
        <LibraryFlyoutRow {row} {corner} />
    {/each}
    {#if corner.hasPile && corner.opensDown}{@render openLibrary()}{/if}
</div>

<script lang="ts">
    import type { DownloadRowPresentation } from "@crest/contracts";

    import { DownloadRowModel } from "../../shell/DownloadsPanel/DownloadRowModel.svelte";
    import DownloadRowText from "../../shell/DownloadsPanel/DownloadRowText.svelte";
    import { DownloadRowWidth } from "../../shell/DownloadsPanel/DownloadRowWidth.svelte";
    import { DownloadPickUp } from "./DownloadPickUp.svelte";
    import DownloadThumbnail from "./DownloadThumbnail.svelte";
    import { DownloadThumbnailStyle } from "./DownloadThumbnailStyle";
    import type { LibraryCornerState } from "./LibraryCornerState.svelte";

    /**
     * A download in the Library button's list, as the Mac's
     * BrowserSidebarLibraryFlyoutRow: its picture whole at 40, its name and
     * what it is doing. A finished file's row opens the file, or picks it up
     * under the pointer, its picture lifted from where it lies (DownloadPickUp).
     * A file that rose out of the pile keeps its picture's place free, since
     * the piled file itself lands there above the list, and is lifted from
     * there.
     */
    let { row, corner }: { row: DownloadRowPresentation; corner: LibraryCornerState } = $props();

    const width = new DownloadRowWidth();
    const model = $derived(corner.rowMenus && new DownloadRowModel(row, corner.rowMenus, width));
    const pickUp = new DownloadPickUp({
        get downloadId() {
            return row.download.id;
        },
        get downloads() {
            return corner.downloads;
        },
        get picture() {
            return corner.picture(row.download.id);
        },
        get hand() {
            return corner.hand(row.download.id);
        },
    });
</script>

{#snippet label()}
    <span class="library-flyout-place" aria-hidden="true" {@attach (node) => corner.attachPlace(row.download.id, node)}>
        {#if !corner.isPiled(row)}
            <span
                class="library-flyout-picture"
                style:opacity={corner.flyout.carriedId === row.download.id ? 0 : undefined}
                {@attach (node) => corner.attachPicture(row.download.id, node)}
            >
                <DownloadThumbnail
                    presentation={row}
                    downloads={corner.downloads}
                    style={DownloadThumbnailStyle.pile}
                />
            </span>
        {/if}
    </span>
    {#if model}<DownloadRowText {model} />{/if}
{/snippet}

{#if row.download.phase.isComplete && row.download.destination}
    <button
        type="button"
        class="library-flyout-row"
        data-library-flyout-row
        aria-label={row.accessibilityLabel}
        {...{ "aria-description": row.accessibilitySummary }}
        {@attach (element) => width.observe(element)}
        {@attach (element) => pickUp.attach(element)}
        onclick={() => corner.openFile(row.download.id)}
    >
        {@render label()}
    </button>
{:else}
    <div
        class="library-flyout-row"
        data-library-flyout-row
        aria-label={row.accessibilityLabel}
        {...{ "aria-description": row.accessibilitySummary }}
        {@attach (element) => width.observe(element)}
    >
        {@render label()}
    </div>
{/if}

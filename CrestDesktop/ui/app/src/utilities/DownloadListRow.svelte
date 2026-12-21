<script lang="ts">
    import type { DownloadUtilityRow } from "@crest/contracts";
    import { UtilitySurface } from "@crest/contracts";

    import type { Downloads } from "../Downloads.svelte";
    import { DownloadRow } from "../shell/DownloadsPanel";
    import type { DownloadRowMenus } from "../shell/DownloadsPanel/DownloadRowMenus";
    import { DownloadPickUp } from "./Library/DownloadPickUp.svelte";
    import DownloadThumbnail from "./Library/DownloadThumbnail.svelte";
    import { DownloadThumbnailStyle } from "./Library/DownloadThumbnailStyle";
    import LibraryBadge from "./Library/LibraryBadge.svelte";

    /**
     * One download's row in the sidebar's Downloads list, drawn by DownloadRow
     * from the core's DownloadUtilityRow while the window has its downloads,
     * a finished file's picture whole at 32, as the Mac's row style, which
     * the hand lifts as it picks the file up (DownloadPickUp).
     */
    let { row, downloads, menus }: { row: DownloadUtilityRow; downloads: Downloads | null; menus: DownloadRowMenus } =
        $props();

    let lifted = $state<HTMLElement>();
    const pickUp = new DownloadPickUp({
        get downloadId() {
            return DownloadPickUp.finished(row.presentation.download);
        },
        get downloads() {
            return downloads;
        },
        get picture() {
            return lifted ?? null;
        },
        hand: null,
    });
</script>

{#if downloads}
    <div class="utility-row-download">
        <DownloadRow presentation={row.presentation} {menus} pickUp={(element) => pickUp.attach(element)}>
            {#snippet picture()}<span class="library-mark">
                    <DownloadThumbnail
                        presentation={row.presentation}
                        {downloads}
                        style={DownloadThumbnailStyle.row}
                        carried={pickUp.isCarried}
                        bind:element={lifted}
                    />
                    <LibraryBadge surface={UtilitySurface.downloads} />
                </span>{/snippet}
        </DownloadRow>
    </div>
{/if}

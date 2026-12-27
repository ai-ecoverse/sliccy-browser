<script lang="ts">
    import { entranceScale, motion as tokens } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import DownloadThumbnail from "./DownloadThumbnail.svelte";
    import { DownloadThumbnailStyle } from "./DownloadThumbnailStyle";
    import type { LibraryCornerState } from "./LibraryCornerState.svelte";

    /**
     * The new files waiting in the Library button, as the Mac's
     * BrowserSidebarLibraryStack: a little pile over the button, the newest on
     * top and the ones under it turned aside, so they read as things set down
     * on one another. The top one rises a little to the pointer resting on the
     * button and settles back as it is pressed. Each file is one picture
     * wherever it goes: it rises into its row as the button's list opens,
     * growing and straightening, and settles back as the list closes, with
     * nothing fading on the way. A file arriving grows in where it lies, and
     * one picked up leaves its place empty while it travels.
     */
    let { corner }: { corner: LibraryCornerState } = $props();
</script>

{#each corner.stacked as row, index (row.download.id)}
    <span
        class="library-pile-file"
        aria-hidden="true"
        style:transform={corner.pileTransform(row.download.id, index)}
        style:transition={corner.pileTransition}
        style:opacity={corner.flyout.carriedId === row.download.id ? 0 : undefined}
        style:z-index={corner.stacked.length - index}
        transition:Presence.transition={{ pose: { scale: entranceScale, opacity: 0 }, timing: tokens.collection }}
        {@attach (node) => corner.attachPicture(row.download.id, node)}
    >
        <DownloadThumbnail presentation={row} downloads={corner.downloads} style={DownloadThumbnailStyle.pile} />
    </span>
{/each}

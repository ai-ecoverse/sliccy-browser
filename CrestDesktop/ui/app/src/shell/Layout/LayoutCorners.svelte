<script lang="ts">
    import { DesignSpacing } from "@crest/contracts";

    import type { LayoutPieces } from "./LayoutPieces.svelte";
    import LayoutRowView from "./LayoutRowView.svelte";

    /** The corners of the window that are sections of their own, as the Mac's `BrowserLayoutCornerView`: a row each, level with its bar's. */
    let { pieces }: { pieces: LayoutPieces } = $props();
</script>

{#each pieces.layout.ownCorners as { corner, owner, frame, row, endInset } (corner.name)}
    <div
        class={["layout-bar layout-corner", corner.bar.name, corner.side.name]}
        role="group"
        aria-label={owner.title}
        style:width="{pieces.layout.beside(corner.side, frame.width)}px"
        style:padding-inline-end="{Math.max(endInset, DesignSpacing.small.points)}px"
        style:height="{frame.height}px"
    >
        {#if row}<LayoutRowView {row} {pieces} />{/if}
    </div>
{/each}

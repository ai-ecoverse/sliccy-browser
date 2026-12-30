<script lang="ts">
    import { type LayoutEdgePlacement, LayoutPieceKind } from "@crest/contracts";

    import { LayoutItems } from "./LayoutItems";
    import LayoutItemView from "./LayoutItemView.svelte";
    import type { LayoutPieces } from "./LayoutPieces.svelte";

    /**
     * The band of a side along the window's top, which moves the window: its
     * first row, clear of what a bar or the window's own buttons hold in the
     * corner, or without one the room that row would take, where nothing else
     * moves the window. It comes after the side's lists, drawn first: Chromium
     * lays each box's drag area over those before it and doesn't clip them to
     * scrolling, so a list scrolled up beneath the row would otherwise take
     * back the stretch that moves the window.
     */
    let { side, pieces }: { side: LayoutEdgePlacement; pieces: LayoutPieces } = $props();

    const title = $derived(LayoutItems.titleRow(side));
</script>

{#if title}
    <div
        class="sidebar-title-row"
        style:padding-inline-start="{LayoutItems.titleInset(side.headStartInset)}px"
        style:padding-inline-end="{LayoutItems.titleInset(side.headEndInset)}px"
    >
        <LayoutItemView item={title} form={side.form} {pieces} />
    </div>
{:else if side.leavesTitleBand}
    <div class="sidebar-title-room" style:height="{LayoutPieceKind.rowPoints}px"></div>
{/if}

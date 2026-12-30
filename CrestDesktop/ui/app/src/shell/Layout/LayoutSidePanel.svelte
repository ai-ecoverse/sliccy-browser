<script lang="ts">
    import { BrowserCommand, type LayoutEdgePlacement } from "@crest/contracts";

    import LibraryCornerLayer from "../../utilities/Library/LibraryCornerLayer.svelte";
    import { LayoutItems } from "./LayoutItems";
    import type { LayoutPieces } from "./LayoutPieces.svelte";
    import LayoutSideLinesView from "./LayoutSideLinesView.svelte";
    import LayoutSideTitle from "./LayoutSideTitle.svelte";

    /** What a side of the window holds where the Space's tabs stand somewhere else, as the Mac's `BrowserLayoutSideContent`. */
    let { side, pieces }: { side: LayoutEdgePlacement; pieces: LayoutPieces } = $props();

    const title = $derived(LayoutItems.titleRow(side));
    const { head, body, foot } = $derived(side.parts);
</script>

<div class={["sidebar side-panel", side.form.isRail && "rail"]} role="group" aria-label={side.edge.title}>
    <LayoutSideLinesView items={title ? head.slice(1) : head} {side} {pieces} />
    <LayoutSideLinesView items={body} {side} {pieces} />
    <div class="side-room"></div>
    <LayoutSideLinesView items={foot} {side} {pieces} />
    {#if LayoutItems.run([...head, ...body, ...foot], BrowserCommand.toggleLibrary)}
        <LibraryCornerLayer corner={pieces.corner} />
    {/if}
    <LayoutSideTitle {side} {pieces} />
</div>

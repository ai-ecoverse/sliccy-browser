<script lang="ts">
    import { LayoutEdge } from "@crest/contracts";
    import { motion } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import { SpaceAccess } from "../../spaces/SpaceAccess";
    import LibraryPane from "../../utilities/Library/LibraryPane.svelte";
    import { SpaceBanner } from "../SpaceBanner";
    import type { LayoutPieces } from "./LayoutPieces.svelte";

    /**
     * The Library as a sidebar of its own, for a layout with no wide side for
     * it to cover, as the Mac's `BrowserLayoutLibraryPanel`: a floating card
     * that slides in over the page from the edge nearest the button that
     * opened it, with its own search. The page keeps its size.
     */
    let { pieces }: { pieces: LayoutPieces } = $props();

    const { session, space, projection } = $derived(pieces);
    const trails = $derived(pieces.layout.placement?.libraryEdge === LayoutEdge.trailing);
    const isOpen = $derived(
        pieces.libraryStandsAlone &&
            pieces.utilities.isOpen &&
            !(session.coreVersion, SpaceAccess.shared.isLocked(session.core, space)),
    );
    const slide = $derived({
        pose: { x: (trails ? 1 : -1) * (LayoutEdge.standardSideWidth + 14) },
        timing: motion.spaceSwipe,
    });
</script>

{#if isOpen}
    <aside
        class={["library-panel", trails && "trails"]}
        style:width="{LayoutEdge.standardSideWidth}px"
        transition:Presence.transition={slide}
    >
        <div class="sidebar-card-dressing" aria-hidden="true">
            <SpaceBanner spaces={projection.spaces} spaceId={space.id} paints={session.paints} />
            <div class="sidebar-card-sheen"></div>
        </div>
        <div class="sidebar-card-border" aria-hidden="true"></div>
        {#key space.id}
            <LibraryPane
                {session}
                presentation={pieces.utilities}
                {space}
                downloads={pieces.downloads}
                menus={pieces.menus}
                live
                showsSearch
            />
        {/key}
    </aside>
{/if}

<script lang="ts">
    import { SpaceBanner } from "../SpaceBanner";
    import type { LayoutPieces } from "./LayoutPieces.svelte";

    /** What a bar that hides lies on over the page: the window's own ground where the bar stands. */
    let { pieces }: { pieces: LayoutPieces } = $props();

    const { session, space, projection } = $derived(pieces);
</script>

<div class="bar-ground" aria-hidden="true">
    <div class="bar-ground-window">
        <SpaceBanner spaces={projection.spaces} spaceId={space.id} paints={session.paints} />
    </div>
</div>

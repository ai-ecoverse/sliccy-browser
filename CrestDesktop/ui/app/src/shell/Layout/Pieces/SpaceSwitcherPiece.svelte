<script lang="ts">
    import SpaceColumn from "../../../spaces/SpaceColumn.svelte";
    import SpaceSwitcher from "../../../spaces/SpaceSwitcher.svelte";
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /** Every Space, to switch to in one click. */
    let { form, pieces }: LayoutPieceProps = $props();
</script>

{#if form.isRail}
    <SpaceColumn
        session={pieces.session}
        spaces={pieces.projection.spaces}
        selectedId={pieces.space.id}
        onSelect={(spaceId) => pieces.selectSpace(spaceId)}
        onCrestMenu={(spaceId, event) => pieces.openSpaceMenu(spaceId, event)}
    />
{:else}
    <SpaceSwitcher
        spaces={pieces.projection.spaces}
        selectedId={pieces.space.id}
        appearance={pieces.session.appearance}
        paints={pieces.session.paints}
        onSelect={(spaceId) => pieces.selectSpace(spaceId)}
        onReorder={(spaceIds) => pieces.reorderSpaces(spaceIds)}
        onCrestMenu={(spaceId, event) => pieces.openSpaceMenu(spaceId, event)}
    />
{/if}

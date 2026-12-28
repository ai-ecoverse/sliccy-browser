<script lang="ts">
    import { LayoutPieceKind } from "@crest/contracts";

    import { SpaceSymbolArtwork } from "../../../../spaces/SpaceIdentity";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** Every Space's crest, the shown one on its plate, or the shown one alone with its name. */
    let { piece, form, contents }: LayoutFaceProps = $props();

    const isAlone = $derived(piece.kind === LayoutPieceKind.spaceSelector);
    const spaces = $derived(isAlone ? [contents.space] : contents.spaces);
</script>

<span class={["layout-face-line", form.isRail && "down"]}>
    {#each spaces as space (space.id)}
        {@const { look, paint, symbol, requiresAuthentication: locked } = space.settings}
        <span class={["layout-face-cell", !isAlone && space.id === contents.space.id && "shown"]}>
            <SpaceSymbolArtwork {symbol} branding={look} {paint} {locked} size={18} lockSize={6} />
        </span>
    {/each}
    {#if isAlone && !form.isRail}<span class="layout-face-text">{contents.space.settings.name}</span>{/if}
</span>

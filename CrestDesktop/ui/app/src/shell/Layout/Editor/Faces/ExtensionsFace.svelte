<script lang="ts">
    import { ActionArtwork } from "../../../ExtensionActions";
    import type { LayoutFaceProps } from "./LayoutFaceProps";
    import PlaceFace from "./PlaceFace.svelte";

    /** The extensions the Space pins, and a place in each other cell of the piece's room. */
    let { piece, room, contents }: LayoutFaceProps = $props();

    const extensions = $derived(contents.extensions.slice(0, room.cells));
</script>

<span
    class="layout-face-cells extensions"
    style:grid-template-columns="repeat({room.across}, minmax(0, 1fr))"
    style:grid-template-rows="repeat({room.down}, minmax(0, 1fr))"
>
    {#each extensions as action (action.id)}
        <span class="layout-face-cell"><ActionArtwork {action} size={16} /></span>
    {/each}
    {#each { length: room.cells - extensions.length } as _, index (index)}
        <PlaceFace symbol={piece.kind.symbol} />
    {/each}
</span>

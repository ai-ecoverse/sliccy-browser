<script lang="ts">
    import { LayoutPieceKind } from "@crest/contracts";

    import SpaceSelectorPiece from "../../Pieces/SpaceSelectorPiece.svelte";
    import SpaceSwitcherPiece from "../../Pieces/SpaceSwitcherPiece.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The window's own picker of Spaces, still. */
    let { piece, form, contents }: LayoutFaceProps = $props();

    const Picker = $derived(piece.kind === LayoutPieceKind.spaceSelector ? SpaceSelectorPiece : SpaceSwitcherPiece);
</script>

<span class="layout-face-spaces"><Picker {piece} {form} pieces={contents.pieces} /></span>

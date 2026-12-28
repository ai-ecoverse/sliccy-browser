<script lang="ts">
    import { PinnedExtensionStrip } from "../../ExtensionActions";
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /** The Space's pinned extensions, a cell each, which a locked Space hides as the Mac's does. */
    let { pieces }: LayoutPieceProps = $props();
</script>

{#if !pieces.projection.shownSpaceLocked}
    <PinnedExtensionStrip
        session={pieces.session}
        menus={pieces.menus}
        space={pieces.space}
        pageId={pieces.page?.id ?? null}
        pageKey={pieces.extensionPageKey}
        live
    />
{/if}

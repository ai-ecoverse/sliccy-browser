<script lang="ts">
    import AppMenuButton from "../../AppMenuButton.svelte";
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /** What opens the window's application menu, where the Mac's window buttons are a piece. */
    let { pieces }: LayoutPieceProps = $props();
</script>

<AppMenuButton menu={pieces.appMenu} />

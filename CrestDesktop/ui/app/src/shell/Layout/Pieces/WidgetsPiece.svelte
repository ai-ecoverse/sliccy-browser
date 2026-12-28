<script lang="ts">
    import SidebarWidgets from "../../SidebarWidgets/SidebarWidgets.svelte";
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /** What's playing, a waiting update and other widgets, as one deck. */
    let { pieces }: LayoutPieceProps = $props();
</script>

<SidebarWidgets session={pieces.session} />

<script lang="ts">
    import Sidebar from "../../Sidebar/Sidebar.svelte";
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /**
     * The Space's tabs across a bar: the sidebar's own list, its rows side by
     * side as chips after the pinned tabs. A side draws them itself, in the
     * Space's page.
     */
    let { pieces }: LayoutPieceProps = $props();

    const { projection } = $derived(pieces);
</script>

<Sidebar
    session={pieces.session}
    space={pieces.space}
    spaces={projection.spaces}
    shownTabId={projection.shownTabId}
    shownTabs={projection.shownTabs}
    page={projection.page}
    pagesByTab={projection.pagesByTab}
    previews={pieces.previews}
    downloads={pieces.downloads}
    windowSidebar={pieces.sidebar}
    sidebarMenus={pieces.sidebarMenus}
    utilityPresentation={pieces.utilities}
    {pieces}
    isAcross
/>

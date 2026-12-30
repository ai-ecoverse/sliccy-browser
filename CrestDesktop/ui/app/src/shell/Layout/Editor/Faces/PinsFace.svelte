<script lang="ts">
    import { LayoutForm } from "@crest/contracts";

    import TabIcon from "../../../Sidebar/TabIcon.svelte";
    import { SidebarLayout } from "../../../SidebarLayout";
    import type { LayoutFaceProps } from "./LayoutFaceProps";
    import PlaceFace from "./PlaceFace.svelte";

    /** The Space's pinned tabs as the window's tiles, and a place for each more the piece holds. */
    let { form, room, contents }: LayoutFaceProps = $props();

    const appearance = $derived(contents.session.appearance.current);
    const isGrid = $derived(form === LayoutForm.column);
    const columns = $derived(
        isGrid
            ? SidebarLayout.pinCapacity(
                  room.width,
                  appearance.tabSize,
                  appearance.pinSpacing,
                  appearance.pinLayout.preferredColumns,
              )
            : room.across,
    );
    const places = $derived(Math.max(0, columns * room.down - contents.pins.length));
</script>

<span class={isGrid ? "pinned-grid" : "layout-face-cells"} style:--pin-columns={columns}>
    {#each contents.pins as tab (tab.id)}
        <span class="pinned-tile">
            <TabIcon session={contents.session} {tab} pageId={contents.pageOf(tab)} size={isGrid ? 18 : 16} />
        </span>
    {/each}
    {#each { length: places } as _, index (index)}<PlaceFace />{/each}
</span>

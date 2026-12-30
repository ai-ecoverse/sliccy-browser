<script lang="ts">
    import { LayoutForm } from "@crest/contracts";

    import SidebarWidgets from "../../SidebarWidgets/SidebarWidgets.svelte";
    import SidebarWidgetSmallForm from "../../SidebarWidgets/SidebarWidgetSmallForm.svelte";
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /**
     * What's playing, a waiting update and other widgets: one deck down a wide
     * side, and the front widget's small form anywhere else.
     */
    let { form, pieces }: LayoutPieceProps = $props();
</script>

{#if form === LayoutForm.column}
    <SidebarWidgets session={pieces.session} />
{:else}
    <SidebarWidgetSmallForm session={pieces.session} {form} />
{/if}

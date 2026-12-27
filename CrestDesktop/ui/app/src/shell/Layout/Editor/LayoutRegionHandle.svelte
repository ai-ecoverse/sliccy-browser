<script lang="ts">
    import { CommandTooltip } from "../../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../../SymbolIcon.svelte";
    import type { LayoutEditorRegion } from "./LayoutEditorRegion";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";

    /** The handle in the middle of a side's or bar's inner edge, as the Mac's `BrowserLayoutEditorRegionHandle`: dragged it sizes it, clicked it picks it. */
    let { editor, region }: { editor: LayoutEditorSession; region: LayoutEditorRegion } = $props();

    const { edge, joint } = $derived(region);
    const isHeld = $derived(editor.edges.dragged === edge);
    const isPicked = $derived(editor.selection?.edge === edge);
    const hint = $derived(
        edge.isSide ? "Drag to resize. Click for its settings." : "Drag for rows. Click for its settings.",
    );
</script>

<button
    type="button"
    class={["layout-editor-handle", edge.isSide ? "side" : "bar", edge.name, (isHeld || isPicked) && "held"]}
    tabindex="-1"
    aria-label={edge.title}
    aria-pressed={isPicked}
    style:left="{joint.x}px"
    style:top="{joint.y}px"
    onpointerdown={(event) => editor.edges.press(event, edge)}
    onclick={(event) => editor.edges.click(event, edge)}
    {@attach CommandTooltip.of(() => ({ title: hint }))}
>
    <i></i>
    {#if isHeld}
        <span class="layout-editor-chip">{region.size}</span>
    {:else if region.region.autoHides}
        <SymbolIcon name="eye.slash" size={11} />
    {/if}
</button>

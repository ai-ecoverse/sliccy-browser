<script lang="ts">
    import type { StandingOpening } from "@crest/contracts";

    import { CommandTooltip } from "../../../keys/CommandTooltip.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";

    /** The grip along an edge the layout leaves closed, dragged or clicked to open a side or a bar there. */
    let { editor, opening }: { editor: LayoutEditorSession; opening: StandingOpening } = $props();

    const { edge, frame } = $derived(opening);
    const label = $derived(`Open ${edge.title}`);
</script>

<button
    type="button"
    class={[
        "layout-editor-opening",
        edge.isSide ? "side" : "bar",
        edge.name,
        editor.carry.isLifted && "offered",
        editor.carry.along === edge && "aimed",
    ]}
    tabindex="-1"
    aria-label={label}
    style:left="{frame.x}px"
    style:top="{frame.y}px"
    style:width="{frame.width}px"
    style:height="{frame.height}px"
    onpointerdown={(event) => editor.edges.press(event, edge)}
    onclick={(event) => editor.edges.clickOpening(event, edge)}
    {@attach CommandTooltip.of(() => ({ title: label }))}
>
    <i></i>
</button>

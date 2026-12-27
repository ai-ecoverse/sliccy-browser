<script lang="ts">
    import { untrack } from "svelte";

    import { type LayoutCornerPlacement, LayoutEdge } from "@crest/contracts";

    import { CommandTooltip } from "../../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../../SymbolIcon.svelte";
    import { LayoutCornerDrag } from "./LayoutCornerDrag.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";

    /** The joint where a side meets a bar, dragged to say which of them the window's corner belongs to. */
    let { editor, placed }: { editor: LayoutEditorSession; placed: LayoutCornerPlacement } = $props();
    const drag = untrack(() => new LayoutCornerDrag(editor, () => placed.corner));

    const { corner, frame, owner } = $derived(placed);
    const isTrailing = $derived(corner.side === LayoutEdge.trailing);
    const isBottom = $derived(corner.bar === LayoutEdge.bottom);
    const isAimed = $derived(editor.carry.into === corner && !owner.holdsPieces);
    const isOpen = $derived(isAimed || drag.pending !== null || editor.selection?.corner === corner);
</script>

<button
    type="button"
    class={["layout-editor-corner", isOpen && "open"]}
    tabindex="-1"
    aria-label={corner.title}
    title={LayoutEditorText.owner(owner, corner)}
    style:left="{isTrailing ? frame.x : frame.x + frame.width}px"
    style:top="{isBottom ? frame.y : frame.y + frame.height}px"
    onpointerdown={(event) => drag.press(event)}
    onclick={(event) => drag.click(event)}
    {@attach CommandTooltip.of(() => ({
        title: "Drag along the bar or the sidebar to give it this corner, or outward to make it its own",
    }))}
>
    <i style:transform="scale({isAimed ? 1 : isTrailing ? -1 : 1}, {isAimed ? 1 : isBottom ? -1 : 1})">
        <SymbolIcon name={isAimed ? "plus" : (drag.pending ?? owner).symbol} size={10} />
    </i>
</button>

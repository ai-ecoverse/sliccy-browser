<script lang="ts">
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import type { LayoutShareLine } from "./LayoutShareLine";

    /** The line between the picked piece and the one it grows beside, which says both shares while it is dragged. */
    let { editor, line }: { editor: LayoutEditorSession; line: LayoutShareLine } = $props();

    const { x, y, width, height } = $derived(line.hitFrame);
</script>

<!-- The settings column splits the room without a pointer. -->
<div
    class={["layout-editor-share", line.isAcross ? "across" : "down", editor.sharing.isHeld && "held"]}
    role="presentation"
    style:left="{x}px"
    style:top="{y}px"
    style:width="{width}px"
    style:height="{height}px"
    onpointerdown={(event) => editor.sharing.press(event, line)}
>
    {#if editor.sharing.isHeld}<span class="layout-editor-chip">{line.text}</span>{/if}
</div>

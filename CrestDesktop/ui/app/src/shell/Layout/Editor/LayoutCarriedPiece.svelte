<script lang="ts">
    import { LayoutForm } from "@crest/contracts";

    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import LayoutPieceFace from "./LayoutPieceFace.svelte";

    /** What the pointer carries, held where it was pressed and kept inside the window, with why it can't land under it. */
    let { editor }: { editor: LayoutEditorSession } = $props();

    const { carry } = $derived(editor);
    const size = $derived(carry.carried?.size ?? { width: 0, height: 0 });
    const left = $derived((carry.pointer?.x ?? 0) - carry.grabbed * size.width);
    const top = $derived((carry.pointer?.y ?? 0) - size.height / 2);
</script>

{#if carry.piece && carry.pointer}
    <div
        class={["layout-editor-carried", carry.problem && "refused"]}
        style:width="{size.width}px"
        style:height="{size.height}px"
        style:left="{Math.max(0, Math.min(left, window.innerWidth - size.width))}px"
        style:top="{Math.max(0, Math.min(top, window.innerHeight - size.height))}px"
    >
        <LayoutPieceFace piece={carry.piece} form={LayoutForm.row} contents={editor.contents} />
        {#if carry.problem}<span class="layout-editor-problem">{carry.problem}</span>{/if}
    </div>
{/if}

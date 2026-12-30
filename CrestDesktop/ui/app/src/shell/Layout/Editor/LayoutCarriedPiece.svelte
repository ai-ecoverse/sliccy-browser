<script lang="ts">
    import { LayoutCarriedPicture } from "./LayoutCarriedPicture";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import LayoutPieceFace from "./LayoutPieceFace.svelte";

    /** What the pointer carries, held where it was pressed and kept inside the window, with why it can't land under it. */
    let { editor }: { editor: LayoutEditorSession } = $props();

    const { carry } = $derived(editor);
    const picture = $derived(carry.carried && new LayoutCarriedPicture(carry.carried, editor.samples));
    const width = $derived((picture?.width ?? 0) * (picture?.scale ?? 1));
    const height = $derived((picture?.height ?? 0) * (picture?.scale ?? 1));
    const left = $derived((carry.pointer?.x ?? 0) - carry.grabbed * width);
    const top = $derived((carry.pointer?.y ?? 0) - height / 2);
</script>

{#if picture && carry.pointer}
    <div
        class={["layout-editor-carried", carry.problem && "refused"]}
        style:width="{width}px"
        style:height="{height}px"
        style:left="{Math.max(0, Math.min(left, window.innerWidth - width))}px"
        style:top="{Math.max(0, Math.min(top, window.innerHeight - height))}px"
    >
        <span style:width="{picture.width}px" style:height="{picture.height}px" style:scale={picture.scale}>
            <LayoutPieceFace piece={picture.piece} form={picture.form} room={picture.room} contents={editor.contents} />
        </span>
        {#if carry.problem}<span class="layout-editor-problem">{carry.problem}</span>{/if}
    </div>
{/if}

<script lang="ts">
    import { LayoutForm, type LayoutPieceKind } from "@crest/contracts";

    import SymbolIcon from "../../../SymbolIcon.svelte";
    import PlaceFace from "./Faces/PlaceFace.svelte";
    import { LayoutComponentSamples } from "./LayoutComponentSamples.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import LayoutPieceFace from "./LayoutPieceFace.svelte";
    import { LayoutPlateCorners } from "./LayoutPlateCorners";
    import type { LayoutTrayModel } from "./LayoutTrayModel.svelte";

    /**
     * A component of the tray, as the Mac's `BrowserLayoutEditorComponentTile`:
     * pictured as a piece of it starts down a sidebar, to drag onto an edge or
     * click to add, with a check once the layout holds the one it may.
     */
    let {
        editor,
        model,
        kind,
        width,
    }: { editor: LayoutEditorSession; model: LayoutTrayModel; kind: LayoutPieceKind; width: number } = $props();

    const tallest = 96;
    const isUsedUp = $derived(model.isUsedUp(kind));
    const { samples } = $derived(editor);
    const corners = $derived(new LayoutPlateCorners(kind, LayoutForm.column, editor.session.appearance.current));
    const height = $derived(samples.height(kind) ?? 0);
    const scale = $derived(Math.min(1, width / samples.width, tallest / Math.max(height, 1)));
</script>

<button
    type="button"
    class={["layout-tray-tile", isUsedUp && "used"]}
    aria-label={kind.title}
    aria-disabled={isUsedUp}
    title={isUsedUp ? LayoutEditorText.inLayout : kind.summary}
    style:width="{width}px"
    onpointerdown={(event) => model.pressKind(event, kind)}
    onclick={(event) => model.clickKind(event, kind)}
>
    <span class="layout-tray-picture">
        {#if !LayoutComponentSamples.standsDown(kind)}
            <span class="layout-tray-sample group"><PlaceFace symbol="plus" /></span>
        {:else if height > 0}
            <span class="layout-tray-sample" style:width="{samples.width * scale}px" style:height="{height * scale}px">
                <span
                    class="layout-tray-plate"
                    style:width="{samples.width}px"
                    style:height="{height}px"
                    style:border-radius="{corners.radius}px"
                    style:scale
                >
                    <LayoutPieceFace
                        piece={LayoutComponentSamples.piece(kind)}
                        form={LayoutForm.column}
                        room={samples.room(kind)}
                        contents={editor.contents}
                    />
                </span>
                {#if isUsedUp}
                    <i class="layout-editor-check"><SymbolIcon name="checkmark" size={10} strokeWidth={3.5} /></i>
                {/if}
            </span>
        {/if}
    </span>
    <span class="layout-tray-name">{kind.title}</span>
</button>

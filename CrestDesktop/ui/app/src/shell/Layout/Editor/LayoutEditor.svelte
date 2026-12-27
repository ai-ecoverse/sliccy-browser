<script lang="ts">
    import { untrack } from "svelte";

    import { motion as tokens } from "@crest/design";

    import { Presence } from "../../../animation/Presence";
    import { SurfaceFocus } from "../../SurfaceFocus";
    import type { WindowChromeLayout } from "../../WindowChromeLayout.svelte";
    import type { LayoutPieces } from "../LayoutPieces.svelte";
    import LayoutCanvasPiece from "./LayoutCanvasPiece.svelte";
    import LayoutCarriedPiece from "./LayoutCarriedPiece.svelte";
    import LayoutCornerHandle from "./LayoutCornerHandle.svelte";
    import { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import type { LayoutEditorState } from "./LayoutEditorState.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import LayoutOpeningGrip from "./LayoutOpeningGrip.svelte";
    import { LayoutPlace } from "./LayoutPlace";
    import LayoutRegionHandle from "./LayoutRegionHandle.svelte";
    import LayoutShareHandle from "./LayoutShareHandle.svelte";
    import LayoutTray from "./LayoutTray.svelte";
    import "../../../settings/settings.css";
    import "./layout-editor.css";

    /**
     * The layout editor over the window, as the Mac's
     * `BrowserLayoutEditorView`: every piece where the window has it, to drag,
     * size and take out, and the controls in the page's place.
     */
    let {
        presentation,
        pieces,
        chrome,
    }: { presentation: LayoutEditorState; pieces: LayoutPieces; chrome: WindowChromeLayout } = $props();
    const editor = untrack(() => new LayoutEditorSession(presentation, pieces, chrome));
    untrack(() => presentation.attach(editor));

    const standing = $derived(editor.standing);
    const places = $derived(editor.rendered ? LayoutPlace.all(editor.rendered) : []);
</script>

<div
    bind:this={editor.element}
    class={["layout-editor", editor.isHolding && "holding"]}
    role="dialog"
    aria-modal="true"
    aria-label={LayoutEditorText.title}
    tabindex="-1"
    transition:Presence.transition|global={{ pose: { opacity: 0 }, timing: tokens.surface }}
    {@attach SurfaceFocus.hold(true)}
>
    <!-- The empty canvas lets go of what is picked; Escape does the same from the keyboard. -->
    <div class="layout-editor-ground" role="presentation" onclick={() => editor.letGo()}></div>
    {#if standing}
        {#each editor.regions as region (region.edge.name)}
            {@const { x, y, width, height } = region.placed.frame}
            <div
                class={["layout-editor-section", editor.carry.along === region.edge && "aimed"]}
                style:left="{x}px"
                style:top="{y}px"
                style:width="{width}px"
                style:height="{height}px"
            ></div>
        {/each}
        {#each standing.window.corners.filter((corner) => corner.owner.holdsPieces) as corner (corner.corner.name)}
            {@const { x, y, width, height } = corner.frame}
            <div
                class={["layout-editor-section", editor.carry.into === corner.corner && "aimed"]}
                style:left="{x}px"
                style:top="{y}px"
                style:width="{width}px"
                style:height="{height}px"
            ></div>
        {/each}
        <LayoutTray {editor} frame={standing.tray} />
        {#each standing.openings.filter((candidate) => !editor.isOpen(candidate.edge)) as opening (opening.edge.name)}
            <LayoutOpeningGrip {editor} {opening} />
        {/each}
        {#each standing.pieces as stood (stood.id)}
            {@const place = places.find((candidate) => candidate.piece.id === stood.id)}
            {#if place}
                <LayoutCanvasPiece {editor} piece={place.piece} {stood} />
            {/if}
        {/each}
        {#if editor.shareLine}<LayoutShareHandle {editor} line={editor.shareLine} />{/if}
        {#each editor.regions as region (region.edge.name)}
            <LayoutRegionHandle {editor} {region} />
        {/each}
        {#each standing.window.corners as corner (corner.corner.name)}
            <LayoutCornerHandle {editor} placed={corner} />
        {/each}
        {#if standing.landing && editor.carry.isLifted}
            {@const { x, y, width, height } = standing.landing}
            <div
                class="layout-editor-landing"
                style:left="{x}px"
                style:top="{y}px"
                style:width="{width}px"
                style:height="{height}px"
            ></div>
        {/if}
        <LayoutCarriedPiece {editor} />
    {/if}
</div>

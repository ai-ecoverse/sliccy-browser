<script lang="ts">
    import BarGround from "./BarGround.svelte";
    import EdgeReach from "./EdgeReach.svelte";
    import type { EdgeReveal } from "./EdgeReveal.svelte";
    import type { LayoutPieces } from "./LayoutPieces.svelte";
    import LayoutSidePanel from "./LayoutSidePanel.svelte";

    /**
     * The side across the window from the sidebar, beside the page. One that
     * hides slides in over the page, as the Mac's `BrowserLayoutHidingSide`.
     */
    let { pieces, reveal }: { pieces: LayoutPieces; reveal: EdgeReveal } = $props();

    const side = $derived(pieces.layout.farSide);
</script>

{#if side}
    <EdgeReach edge={side.edge} {reveal} />
    <!-- svelte-ignore a11y_no_static_element_interactions -->
    <div
        bind:this={reveal.element}
        class={["far-side", side.edge.name, reveal.hides && "hiding-bar", reveal.tracksRetreat && "tracking-retreat"]}
        style:top="{side.startInset}px"
        style:bottom="{side.endInset}px"
        style:width="{side.frame.width}px"
        style:translate={reveal.hides ? reveal.translate : null}
        style:transition={reveal.hides ? reveal.transition : null}
        inert={reveal.isConcealed}
        onfocusin={() => reveal.focusMoved()}
        onfocusout={() => reveal.focusMoved()}
        onkeydown={(event) => reveal.keyDown(event)}
    >
        {#if reveal.hides}<BarGround {pieces} />{/if}
        <LayoutSidePanel {side} {pieces} />
    </div>
{/if}

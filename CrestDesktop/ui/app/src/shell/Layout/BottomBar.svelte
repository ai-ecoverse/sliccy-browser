<script lang="ts">
    import { LayoutEdge } from "@crest/contracts";

    import BarGround from "./BarGround.svelte";
    import EdgeReach from "./EdgeReach.svelte";
    import type { EdgeReveal } from "./EdgeReveal.svelte";
    import LayoutBarContent from "./LayoutBarContent.svelte";
    import type { LayoutPieces } from "./LayoutPieces.svelte";

    /** The layout's bar along the window's bottom, beside a sidebar that reaches it. One that hides slides in over the page. */
    let { pieces, reveal }: { pieces: LayoutPieces; reveal: EdgeReveal } = $props();

    const bar = $derived(pieces.layout.bottom);
</script>

{#if bar}
    <EdgeReach edge={LayoutEdge.bottom} {reveal} />
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <footer
        bind:this={reveal.element}
        class={["layout-bar bottom-bar", reveal.hides && "hiding-bar", reveal.tracksRetreat && "tracking-retreat"]}
        aria-label={bar.edge.title}
        style:left="{pieces.layout.beside(LayoutEdge.leading, bar.startInset)}px"
        style:right="{pieces.layout.beside(LayoutEdge.trailing, bar.endInset)}px"
        style:height="{bar.frame.height}px"
        style:translate={reveal.hides ? reveal.translate : null}
        style:transition={reveal.hides ? reveal.transition : null}
        inert={reveal.isConcealed}
        onfocusin={() => reveal.focusMoved()}
        onfocusout={() => reveal.focusMoved()}
        onkeydown={(event) => reveal.keyDown(event)}
    >
        {#if reveal.hides}<BarGround {pieces} />{/if}
        <LayoutBarContent {bar} {pieces} />
    </footer>
{/if}

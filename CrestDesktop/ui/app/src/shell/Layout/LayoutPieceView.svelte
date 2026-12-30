<script lang="ts">
    import type { LayoutPieceProps } from "./LayoutPieceProps";
    import { LayoutPieceRegistry } from "./LayoutPieceRegistry";
    import "./layout.css";

    /** One piece of the window's layout, in the room the core sizes it. */
    let { piece, form, pieces, run, measure }: LayoutPieceProps = $props();

    const Drawn = $derived(run?.leavesOutAll(piece) ? null : LayoutPieceRegistry.of(piece));
    const sizing = $derived(pieces.sizing(piece, form));
    /** The height a row gives it, or the rows it takes down a wide side. What shows only at times takes its own. */
    const height = $derived(
        form.isAcross ? sizing?.fixedHeight : piece.kind.isConditional ? null : sizing?.unitsHeight,
    );
</script>

<div
    class={[
        "layout-piece",
        form.name,
        sizing?.growsAcross && "grows",
        sizing?.leastWidth && "gives-way",
        sizing?.growsDown && "grows-down",
    ]}
    data-layout-piece={piece.kind.name}
    {@attach measure}
    style:--piece-weight={piece.weight}
    style:width={sizing?.fixedWidth ? `${sizing.fixedWidth}px` : null}
    style:min-width={sizing?.leastWidth ? `${sizing.leastWidth}px` : null}
    style:height={height ? `${height}px` : null}
>
    {#if Drawn}<Drawn {piece} {form} {pieces} {run} />{/if}
</div>

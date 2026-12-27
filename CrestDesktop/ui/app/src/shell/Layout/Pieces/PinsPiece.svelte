<script lang="ts">
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /**
     * Where the shown Space's pinned tabs stand apart from its other tabs:
     * tiles in a line across a bar, down a rail, or a grid down a side. The
     * Space's page draws them here, so they stay one list with the rest.
     */
    let { form, pieces }: LayoutPieceProps = $props();
</script>

<div
    class={["sidebar pins-place", form.isAcross && "across", form.isRail && "rail"]}
    data-pins-of={pieces.space.id}
    {@attach pieces.holdPins(form)}
></div>

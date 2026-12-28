<script lang="ts">
    import { untrack } from "svelte";

    import { RovingFocus } from "../../RovingFocus";
    import { LayoutButtonPlaces } from "../LayoutButtonPlaces.svelte";
    import { LayoutButtonRegistry } from "../LayoutButtonRegistry";
    import type { LayoutPieceProps } from "../LayoutPieceProps";

    /** A button, or up to four that stand together, each where the core places it, as the Mac's `BrowserLayoutActionGroup`. */
    const props: LayoutPieceProps = $props();
    const { piece, pieces } = $derived(props);
    const places = new LayoutButtonPlaces(
        untrack(() => props.pieces.session),
        {
            get current() {
                return props;
            },
        },
    );
</script>

<div
    class="layout-actions"
    role={places.buttons.length > 1 ? "toolbar" : undefined}
    aria-label={places.buttons.length > 1 ? piece.kind.title : undefined}
    style:width="{places.width}px"
    style:height="{places.height}px"
    {@attach places.buttons.length > 1 && RovingFocus.toolbar.attach()}
>
    {#each places.buttons as { id, command, frame } (id)}
        {@const Button = LayoutButtonRegistry.of(command)}
        <div
            class="layout-cell"
            style:left="{frame.x}px"
            style:top="{frame.y}px"
            style:width="{frame.width}px"
            style:height="{frame.height}px"
        >
            {#if Button}<Button {command} {pieces} />{/if}
        </div>
    {/each}
</div>

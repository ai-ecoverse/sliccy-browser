<script lang="ts">
    import { type LayoutPiece, SizeLayoutPiece, type StandingPiece } from "@crest/contracts";

    import SymbolIcon from "../../../SymbolIcon.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutPieceChipPlace } from "./LayoutPieceChipPlace";
    import { LayoutPieceReadout } from "./LayoutPieceReadout";
    import { LayoutPieceSide } from "./LayoutPieceSide";
    import type { LayoutPlateCorners } from "./LayoutPlateCorners";

    /** What stands round the picked piece: its grabbers on the line of its ring, and the chip with its size and whether it grows. */
    let {
        editor,
        piece,
        stood,
        corners,
    }: {
        editor: LayoutEditorSession;
        piece: LayoutPiece;
        stood: StandingPiece;
        corners: LayoutPlateCorners;
    } = $props();

    const { frame, resizing } = $derived(stood);
    const readout = $derived(new LayoutPieceReadout(piece, stood).text);
    const sides = $derived(LayoutPieceSide.of(stood, piece.grows));
    const { grabber } = $derived(editor);
    const isLimited = $derived(grabber.isAtLimit);
    const bar = $derived(editor.regions.find(({ edge }) => !edge.isSide && edge === editor.placeOf(piece.id)?.edge));

    let width = $state(0);
    let height = $state(0);
    let windowWidth = $state(0);
    let windowHeight = $state(0);
    const place = $derived(
        editor.standing &&
            new LayoutPieceChipPlace(
                stood,
                { width, height },
                {
                    bar: bar?.frame ?? null,
                    tray: editor.standing.tray,
                    window: { width: windowWidth, height: windowHeight },
                },
            ),
    );
</script>

<svelte:window bind:innerWidth={windowWidth} bind:innerHeight={windowHeight} />

<div
    class={["layout-editor-sizing", grabber.isHeld && "sizing", isLimited && "limited"]}
    style:left="{frame.x}px"
    style:top="{frame.y}px"
    style:width="{frame.width}px"
    style:height="{frame.height}px"
>
    {#each sides as side (side.name)}
        <!-- The settings column sizes the piece without a pointer. -->
        <span
            class={["layout-editor-grabber", side.name, grabber.held === side && "held"]}
            role="presentation"
            onpointerdown={(event) => grabber.press(event, side)}
        >
            {#if side.isCorner}
                <svg viewBox="0 0 24 24" aria-hidden="true">
                    <path d={corners.grabber} />
                    <path d={corners.grabber} />
                </svg>
            {/if}
        </span>
    {/each}
</div>
{#if (readout || resizing.span?.grows) && place && !editor.sharing.isHeld}
    {@const symbol = stood.form.isAcross ? "arrow.left.and.right" : "arrow.up.and.down"}
    <span
        class={["layout-editor-chip sizes", isLimited && "limited"]}
        style:left="{place.x}px"
        style:top="{place.y}px"
        style:visibility={width > 0 ? undefined : "hidden"}
        bind:clientWidth={width}
        bind:clientHeight={height}
    >
        {#if readout}<span class="layout-editor-readout">{readout}</span>{/if}
        {#if readout && resizing.span?.grows}<i></i>{/if}
        {#if resizing.span?.grows}
            <button
                type="button"
                aria-pressed={piece.grows}
                onclick={() =>
                    void editor.change(
                        SizeLayoutPiece({
                            id: piece.id,
                            units: null,
                            grows: !piece.grows,
                            breadth: piece.breadth,
                            lead: piece.lead,
                        }),
                    )}
            >
                <SymbolIcon name={symbol} size={10} strokeWidth={3} />
                Grow
            </button>
        {/if}
    </span>
{/if}

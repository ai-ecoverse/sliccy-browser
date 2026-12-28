<script lang="ts">
    import { type LayoutPiece, SizeLayoutPiece, type StandingPiece } from "@crest/contracts";

    import SymbolIcon from "../../../SymbolIcon.svelte";
    import { LayoutEditorMetrics } from "./LayoutEditorMetrics";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import { LayoutPieceReadout } from "./LayoutPieceReadout";
    import { LayoutPieceSide } from "./LayoutPieceSide";

    /** What stands round the picked piece: its grabbers, its size and whether it grows, and the badge that takes it out. */
    let { editor, piece, stood }: { editor: LayoutEditorSession; piece: LayoutPiece; stood: StandingPiece } = $props();

    const { frame, resizing } = $derived(stood);
    const readout = $derived(new LayoutPieceReadout(piece, stood).text);
    const { badge, badgeReach } = LayoutEditorMetrics;
    const isLow = $derived(frame.y + frame.height + 40 > window.innerHeight);
</script>

{#if !editor.button}
    <div
        class="layout-editor-sizing"
        style:left="{frame.x}px"
        style:top="{frame.y}px"
        style:width="{frame.width}px"
        style:height="{frame.height}px"
    >
        {#each LayoutPieceSide.of(stood) as side (side.name)}
            <!-- The settings column sizes the piece without a pointer. -->
            <span
                class={["layout-editor-grabber", side.name, editor.grabber.held === side && "held"]}
                role="presentation"
                onpointerdown={(event) => editor.grabber.press(event, side)}
            ></span>
        {/each}
        {#if (readout || resizing.span?.grows) && !editor.sharing.isHeld}
            <span class={["layout-editor-chip", isLow && "above"]}>
                {#if readout}<span>{readout}</span>{/if}
                {#if resizing.span?.grows && !editor.grabber.isHeld}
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
                        Grow
                    </button>
                {/if}
            </span>
        {/if}
    </div>
{/if}
{#if (editor.button || !piece.kind.isRequired) && !editor.grabber.isHeld}
    {@const place = stood.buttons.find((candidate) => candidate.cellId === editor.button)?.frame ?? frame}
    <button
        type="button"
        class="layout-editor-badge"
        aria-label="Remove {LayoutEditorText.name(piece)}"
        style:left="{Math.min(place.x + place.width + badgeReach - badge, window.innerWidth - badge - 2)}px"
        style:top="{Math.max(2, place.y - badgeReach)}px"
        onclick={() => void editor.removePicked()}
    >
        <SymbolIcon name="minus" size={10} strokeWidth={3} />
    </button>
{/if}

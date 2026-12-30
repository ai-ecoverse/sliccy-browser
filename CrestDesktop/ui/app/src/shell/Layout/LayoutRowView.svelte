<script lang="ts">
    import { LayoutForm, type LayoutRow } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import ChromeButton from "../ChromeButton.svelte";
    import Popover from "../pickers/Popover.svelte";
    import { LayoutButtonRun } from "./LayoutButtonRun.svelte";
    import { LayoutItems } from "./LayoutItems";
    import type { LayoutPieces } from "./LayoutPieces.svelte";
    import LayoutPieceView from "./LayoutPieceView.svelte";
    import { LayoutRowFolds } from "./LayoutRowFolds.svelte";

    /**
     * A row of pieces across a bar or a side, each as wide as its units or its
     * control, those that grow sharing what is left, as the Mac's
     * `BrowserLayoutRow`. The room between them moves the window, and what a
     * narrow row can't hold opens from its More button.
     */
    let { row, pieces }: { row: LayoutRow; pieces: LayoutPieces } = $props();

    const folds = new LayoutRowFolds({
        get row() {
            return row;
        },
        get pieces() {
            return pieces;
        },
    });
    const { flyout } = folds;
    const run = new LayoutButtonRun({
        get all() {
            return LayoutItems.pieces(row.items);
        },
        get pieces() {
            return pieces;
        },
    });
</script>

<div class="layout-row" bind:clientWidth={folds.width} {@attach run.attend()}>
    {#each folds.shown as piece (piece.id)}
        <LayoutPieceView {piece} form={LayoutForm.row} {pieces} {run} measure={folds.measuring(piece)} />
    {/each}
    {#if folds.folded.length > 0}
        <ChromeButton
            symbol="ellipsis"
            label="More"
            role={glyphs.toolbar}
            className="layout-row-more"
            hasPopup="dialog"
            pressed={flyout.anchor !== null}
            onClick={(button) => flyout.toggle(button)}
        />
        {#if flyout.anchor}
            <Popover
                anchor={flyout.anchor}
                label="More"
                edge="bottom"
                ignore={flyout.button}
                className="layout-row-folded"
                onClose={() => flyout.close()}
            >
                <div class="layout-row" {@attach flyout.contents()}>
                    {#each folds.folded as piece (piece.id)}
                        <LayoutPieceView {piece} form={LayoutForm.row} {pieces} />
                    {/each}
                </div>
            </Popover>
        {/if}
    {/if}
</div>

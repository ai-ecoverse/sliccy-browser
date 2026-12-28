<script lang="ts">
    import type { LayoutSizeControl } from "@crest/contracts";

    import { LayoutEditorText } from "../LayoutEditorText";
    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";
    import { LayoutSizeCells } from "./LayoutSizeCells.svelte";

    /** The piece's size, a cell for each unit it may take, as the Mac's `BrowserLayoutEditorSizeCells`. */
    let { setting, control, piece, editor }: LayoutControlProps<LayoutSizeControl> = $props();
    const cells = new LayoutSizeCells(
        () => control,
        () => piece,
        () => editor,
    );
</script>

<LayoutSettingSection title={setting.title} readout={cells.readout} note={cells.range}>
    <div
        class={["layout-size-cells", control.across.most > 16 && "fine"]}
        style:grid-template-columns="repeat({control.across.most}, minmax(0, 1fr))"
        role="group"
        aria-label={setting.title}
        onpointerleave={() => cells.leave()}
    >
        {#each cells.all as cell (`${cell.across},${cell.down}`)}
            <button
                type="button"
                class={[
                    cells.isTaken(cell) && "taken",
                    cells.isReached(cell) && (cells.refuses ? "refused" : "reached"),
                ]}
                aria-label="{LayoutEditorText.count(cell.across, 'column')} by {cell.down}"
                tabindex={cell.across === control.takenAcross && cell.down === control.takenDown ? 0 : -1}
                onpointerenter={() => cells.enter(cell)}
                onclick={() => cells.pick(cell)}
                onkeydown={(event) => cells.keyDown(event, cell)}
            ></button>
        {/each}
    </div>
</LayoutSettingSection>

<script lang="ts">
    import {
        type LayoutGroupButtonsControl,
        LayoutPieceSetting,
        RemoveLayoutPiece,
        ReorderLayoutAction,
        TakeOutLayoutAction,
    } from "@crest/contracts";

    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import ChromeButton from "../../../ChromeButton.svelte";
    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";
    import LayoutSettingSwitch from "./LayoutSettingSwitch.svelte";

    /** A group's buttons, to pick one, move it among the others, out to a place of its own, or out of the layout. */
    let { setting, control, piece, editor }: LayoutControlProps<LayoutGroupButtonsControl> = $props();

    const cells = $derived(piece.actions?.cells ?? []);
    const index = $derived(cells.findIndex((cell) => cell.id === control.picked));
    const picked = $derived(cells[index]);
    const target = $derived(editor.selected?.target(editor.selected.index + 1));
</script>

<LayoutSettingSection title={setting.title} note={setting.note}>
    <div class="layout-setting-group">
        {#each cells as cell (cell.id)}
            <ChromeButton
                symbol={cell.command ? editor.contents.symbol(cell.command) : "plus"}
                label={cell.command?.title ?? piece.kind.title}
                pressed={cell.id === control.picked}
                className={cell.id === control.picked ? "chosen" : undefined}
                onClick={() => editor.pick(cell.id)}
            />
        {/each}
    </div>
    {#if picked}
        <div class="layout-setting-button">
            <span>{picked.command?.title ?? piece.kind.title}</span>
            <ChromeButton
                symbol="arrow.backward"
                label="Move Earlier"
                disabled={index === 0}
                onClick={() => void editor.change(ReorderLayoutAction({ cellId: picked.id, index: index - 1 }))}
            />
            <ChromeButton
                symbol="arrow.forward"
                label="Move Later"
                disabled={index === cells.length - 1}
                onClick={() => void editor.change(ReorderLayoutAction({ cellId: picked.id, index: index + 1 }))}
            />
            {#if target}
                <ChromeButton
                    symbol="arrow.up.forward.square"
                    label="Take Out of Group"
                    onClick={() =>
                        void editor.change(TakeOutLayoutAction({ cellId: picked.id, id: crypto.randomUUID(), target }))}
                />
            {/if}
            <ChromeButton
                symbol="minus.circle"
                label="Remove from Layout"
                onClick={() => void editor.change(RemoveLayoutPiece({ id: picked.id }))}
            />
        </div>
    {/if}
</LayoutSettingSection>
{#if control.hiding}
    {@const { isOn, toggle } = control.hiding}
    <LayoutSettingSwitch
        title={LayoutPieceSetting.hidesGroupButton.title}
        note={LayoutPieceSetting.hidesGroupButton.note}
        {isOn}
        onChange={() => void editor.make(toggle)}
    />
{/if}

<script lang="ts">
    import { type LayoutGroupButtonsControl, LayoutPieceSetting } from "@crest/contracts";

    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import ChromeButton from "../../../ChromeButton.svelte";
    import { LayoutEditorText } from "../LayoutEditorText";
    import { LayoutGroupPicture } from "../LayoutGroupPicture";
    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";
    import LayoutSettingSwitch from "./LayoutSettingSwitch.svelte";

    /** A group's buttons as they share its room, to pick one, and a menu that moves the picked one or takes it out. */
    let { setting, control, piece, editor }: LayoutControlProps<LayoutGroupButtonsControl> = $props();

    const cells = $derived(piece.actions?.cells ?? []);
    const picked = $derived(cells.find((cell) => cell.id === control.picked));
    const name = $derived(picked?.command ? LayoutEditorText.action(picked.command) : piece.kind.title);
    const picture = $derived(new LayoutGroupPicture(editor.standingOf(piece.id)?.buttons ?? []));
</script>

<LayoutSettingSection title={setting.title} note={setting.note}>
    <div class="layout-group-picture">
        {#each cells as cell (cell.id)}
            {@const share = picture.share(cell.id)}
            {#if share}
                <button
                    type="button"
                    class={["layout-material", cell.id === control.picked && "picked"]}
                    aria-label={cell.command ? LayoutEditorText.action(cell.command) : piece.kind.title}
                    aria-pressed={cell.id === control.picked}
                    style:left="{share.x * 100}%"
                    style:top="{share.y * 100}%"
                    style:width="{share.width * 100}%"
                    style:height="{share.height * 100}%"
                    onclick={() => editor.pick(cell.id)}
                >
                    <SymbolIcon name={cell.command ? editor.contents.symbol(cell.command) : "plus"} size={18} />
                </button>
            {/if}
        {/each}
    </div>
    {#if picked}
        <div class="layout-setting-button">
            {#if picked.command}<SymbolIcon name={editor.contents.symbol(picked.command)} size={16} />{/if}
            <span>{name}</span>
            <ChromeButton
                symbol="ellipsis"
                label="Change {name}"
                hasPopup="menu"
                onClick={(button) => editor.menus.openButton(button, piece, picked.id)}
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

<script lang="ts">
    import { untrack } from "svelte";

    import {
        HoldLayoutButton,
        type LayoutFieldButtonsControl,
        OfferFieldButtons,
        SetLayoutHeldButton,
    } from "@crest/contracts";

    import { CoreAnswer } from "../../../../core/CoreAnswer.svelte";
    import { Segmented } from "../../../../settings/controls";
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import ChromeButton from "../../../ChromeButton.svelte";
    import { LayoutEditorText } from "../LayoutEditorText";
    import ActionMenuButton from "./ActionMenuButton.svelte";
    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";

    /** The buttons an address field holds at one of its ends, each always shown or on hover, with a menu that moves it or takes it out. */
    let { setting, control, piece, editor }: LayoutControlProps<LayoutFieldButtonsControl> = $props();
    const offers = untrack(
        () =>
            new CoreAnswer(
                editor.session,
                () => editor.shown && OfferFieldButtons({ layout: editor.shown, fieldId: piece.id }),
            ),
    );
    const shows = [
        { value: false, label: "Always" },
        { value: true, label: "On Hover" },
    ];
</script>

<LayoutSettingSection title={setting.title} note={setting.note}>
    {#each control.buttons as held (held.id)}
        <div class="layout-setting-button">
            <SymbolIcon name={editor.contents.symbol(held.command)} size={16} />
            <span>{LayoutEditorText.action(held.command)}</span>
            <Segmented
                value={held.showsOnHover}
                choices={shows}
                label={LayoutEditorText.action(held.command)}
                onChange={(showsOnHover) =>
                    void editor.change(SetLayoutHeldButton({ id: held.id, leads: held.leads, showsOnHover }))}
            />
            <ChromeButton
                symbol="ellipsis"
                label="Change {LayoutEditorText.action(held.command)}"
                hasPopup="menu"
                onClick={(button) => editor.menus.openHeld(button, held)}
            />
        </div>
    {/each}
    <ActionMenuButton
        {editor}
        title="Add Button"
        sections={offers.current?.sections ?? []}
        onChoose={(command) =>
            void editor.change(
                HoldLayoutButton({ fieldId: piece.id, command, id: crypto.randomUUID(), leads: control.lead }),
            )}
    />
</LayoutSettingSection>

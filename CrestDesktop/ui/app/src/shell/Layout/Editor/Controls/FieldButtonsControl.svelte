<script lang="ts">
    import { untrack } from "svelte";

    import {
        HideLayoutAction,
        HoldLayoutButton,
        type LayoutFieldButtonsControl,
        LayoutPieceSetting,
        OfferFieldButtons,
        RemoveLayoutPiece,
        SetLayoutHeldButton,
    } from "@crest/contracts";

    import { CoreAnswer } from "../../../../core/CoreAnswer.svelte";
    import { Segmented } from "../../../../settings/controls";
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import ChromeButton from "../../../ChromeButton.svelte";
    import ActionPicker from "./ActionPicker.svelte";
    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";

    /** The buttons an address field holds at one of its ends, each always shown or on hover. */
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
            <SymbolIcon name={editor.contents.symbol(held.command)} size={15} />
            <span>{held.command.title}</span>
            <ChromeButton
                symbol={held.leads ? "arrow.forward" : "arrow.backward"}
                label={held.leads ? "Move to End" : "Move to Start"}
                onClick={() =>
                    void editor.change(
                        SetLayoutHeldButton({ id: held.id, leads: !held.leads, showsOnHover: held.showsOnHover }),
                    )}
            />
            {#if held.command.button?.view.mayHide}
                <ChromeButton
                    symbol="eye.slash"
                    label={LayoutPieceSetting.hidesButton.title}
                    pressed={held.hides}
                    onClick={() => void editor.change(HideLayoutAction({ id: held.id, hides: !held.hides }))}
                />
            {/if}
            <ChromeButton
                symbol="minus.circle"
                label="Remove from Field"
                onClick={() => void editor.change(RemoveLayoutPiece({ id: held.id }))}
            />
            <Segmented
                value={held.showsOnHover}
                choices={shows}
                label={held.command.title}
                onChange={(showsOnHover) =>
                    void editor.change(SetLayoutHeldButton({ id: held.id, leads: held.leads, showsOnHover }))}
            />
        </div>
    {/each}
    <ActionPicker
        {editor}
        title="Add Button"
        sections={offers.current?.sections ?? []}
        onChoose={(command) =>
            void editor.change(
                HoldLayoutButton({ fieldId: piece.id, command, id: crypto.randomUUID(), leads: control.lead }),
            )}
    />
</LayoutSettingSection>

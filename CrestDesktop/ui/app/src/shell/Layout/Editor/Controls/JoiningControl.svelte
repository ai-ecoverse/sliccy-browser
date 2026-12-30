<script lang="ts">
    import { untrack } from "svelte";

    import { JoinLayoutAction, type LayoutJoiningControl, OfferLayoutActions } from "@crest/contracts";

    import { CoreAnswer } from "../../../../core/CoreAnswer.svelte";
    import ActionMenuButton from "./ActionMenuButton.svelte";
    import type { LayoutControlProps } from "./LayoutControlProps";

    /** The actions no button of the layout runs yet, any of which joins the picked group. */
    let { setting, piece, editor }: LayoutControlProps<LayoutJoiningControl> = $props();
    const offers = untrack(
        () =>
            new CoreAnswer(
                editor.session,
                () => editor.shown && OfferLayoutActions({ layout: editor.shown, search: "" }),
            ),
    );
    const sections = $derived(
        (offers.current?.sections ?? [])
            .map(({ section, actions }) => ({ section, actions: actions.filter((action) => !action.placedId) }))
            .filter(({ actions }) => actions.length > 0),
    );
</script>

<section class="layout-setting">
    <ActionMenuButton
        {editor}
        title={setting.title}
        {sections}
        onChoose={(command) =>
            void editor.change(JoinLayoutAction({ pieceId: piece.id, command, id: crypto.randomUUID() }))}
    />
    {#if setting.note}<p class="layout-note">{setting.note}</p>{/if}
</section>

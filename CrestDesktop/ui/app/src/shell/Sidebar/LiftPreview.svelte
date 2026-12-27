<script lang="ts">
    import type { FolderState, TabState } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import type { Session } from "../../Session";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { LiftPreviewModel } from "./LiftPreviewModel.svelte";
    import type { Lift, SidebarLift } from "./SidebarLift.svelte";
    import TabDropParts from "./TabDropParts.svelte";
    import TabIcon from "./TabIcon.svelte";

    /**
     * What a lift carries, under the pointer where it grabbed it, as the Mac's
     * lift preview: a row, or a tile for a pinned tab, a little larger than
     * itself, with a shadow; and beside it why the aimed drop is refused, or
     * what it makes of the tab it is over.
     */
    let {
        session,
        drag,
        lift,
        tab,
        folder,
        pageId,
    }: {
        session: Session;
        drag: SidebarLift;
        lift: Lift;
        tab: TabState | undefined;
        folder: FolderState | undefined;
        pageId: string | null;
    } = $props();

    const model = new LiftPreviewModel({
        get drag() {
            return drag;
        },
        get lift() {
            return lift;
        },
        get tab() {
            return tab;
        },
    });
</script>

<div style:display="contents" {@attach (element) => drag.attachPreview(element)}>
    <div
        class={["lift-preview", (model.tile || model.favicon) && "tile", model.card && "card"]}
        style:translate={model.pointer}
        style:width="{model.width}px"
        style:height="{model.height}px"
        {@attach (element) => model.attach(element)}
        aria-hidden="true"
    >
        {#if tab}
            <TabIcon {session} {tab} {pageId} size={model.iconSize} />
        {/if}
        {#if folder}
            <SymbolIcon name={folder.displaySymbol} role={glyphs.row} />
        {/if}
        {#if !model.tile && !model.favicon}
            <span class="row-title">{tab?.displayTitle ?? folder?.title}</span>
        {/if}
    </div>
    {#if model.floated?.floating}
        {@const { frame } = model.floated.floating}
        <div
            class="drop-cluster"
            style:left="{frame.x}px"
            style:top="{frame.y}px"
            style:width="{frame.width}px"
            style:height="{frame.height}px"
        >
            <TabDropParts drop={model.floated} />
        </div>
    {/if}
    {#if model.note}
        <div
            class="lift-note"
            style:left="{lift.pointer.x + 12}px"
            style:top="{lift.pointer.y + model.height + 12}px"
            role="status"
        >
            {#if lift.refusal}
                <SymbolIcon name="nosign" role={glyphs.row} />
            {/if}
            {model.note}
        </div>
    {/if}
</div>

<script lang="ts">
    import { LayoutForm } from "@crest/contracts";

    import WindowLayoutPicture from "../../../settings/WindowLayoutPicture.svelte";
    import SymbolIcon from "../../../SymbolIcon.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import { LayoutLift } from "./LayoutLift";
    import LayoutPieceFace from "./LayoutPieceFace.svelte";
    import type { LayoutTrayModel } from "./LayoutTrayModel.svelte";

    /** What a layout is made of: presets to start from, components and actions to drag onto an edge or click to add. */
    let { editor, model }: { editor: LayoutEditorSession; model: LayoutTrayModel } = $props();
</script>

<section>
    <h3>{LayoutEditorText.presets}</h3>
    <div class="layout-tray-presets">
        {#each model.presets.cards as card (card.title)}
            <button
                type="button"
                class={["layout-tray-preset", card.isChosen && "chosen"]}
                aria-pressed={card.isChosen}
                onclick={() => void editor.make([card.choosing])}
            >
                <WindowLayoutPicture {card} />
                <span>{card.title}</span>
            </button>
        {/each}
    </div>
</section>
<section>
    <h3>
        {LayoutEditorText.components}
        <span class={["layout-tray-status", (editor.carry.problem || editor.message) && "refused"]} role="status">
            {model.status}
        </span>
    </h3>
    <div class="layout-tray-groups">
        {#each model.groups as group (group.name)}
            <div class="layout-tray-group">
                <h4>{group.title}</h4>
                <div class="layout-tray-tiles">
                    {#each group.members as kind (kind.name)}
                        {@const isUsedUp = model.isUsedUp(kind)}
                        {@const sample = LayoutLift.component(kind).piece}
                        <button
                            type="button"
                            class={["layout-tray-tile", isUsedUp && "used"]}
                            aria-label={kind.title}
                            aria-disabled={isUsedUp}
                            title={isUsedUp ? LayoutEditorText.inLayout : kind.summary}
                            onpointerdown={(event) => model.pressKind(event, kind)}
                            onclick={(event) => model.clickKind(event, kind)}
                        >
                            <span class="layout-tray-sample">
                                <LayoutPieceFace piece={sample} form={LayoutForm.column} contents={editor.contents} />
                            </span>
                            <span>{kind.title}</span>
                            {#if isUsedUp}
                                <i class="layout-tray-check">
                                    <SymbolIcon name="checkmark" size={10} strokeWidth={3} />
                                </i>
                            {/if}
                        </button>
                    {/each}
                </div>
            </div>
        {/each}
    </div>
</section>
<section>
    <h3>
        {LayoutEditorText.actions}
        <input
            type="search"
            class="layout-tray-search"
            placeholder={LayoutEditorText.searchActions}
            aria-label={LayoutEditorText.searchActions}
            bind:value={editor.search}
        />
    </h3>
    {#each model.sections as { section, actions } (section.name)}
        <h4>{section.title}</h4>
        <div class="layout-tray-actions">
            {#each actions as { command, placedId } (command.name)}
                <button
                    type="button"
                    class={["layout-tray-action", placedId && "used"]}
                    title={placedId ? LayoutEditorText.inLayout : command.title}
                    onpointerdown={(event) => model.pressAction(event, command, placedId)}
                    onclick={(event) => model.clickAction(event, command, placedId)}
                >
                    <SymbolIcon name={editor.contents.symbol(command)} size={18} />
                    <span>{command.title}</span>
                    {#if placedId}
                        <i class="layout-tray-check"><SymbolIcon name="checkmark" size={10} strokeWidth={3} /></i>
                    {/if}
                </button>
            {/each}
        </div>
    {:else}
        <p class="layout-note">{LayoutEditorText.noActions}</p>
    {/each}
</section>

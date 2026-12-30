<script lang="ts">
    import { glyphs } from "@crest/design";

    import WindowLayoutPicture from "../../../settings/WindowLayoutPicture.svelte";
    import SymbolIcon from "../../../SymbolIcon.svelte";
    import LayoutComponentTile from "./LayoutComponentTile.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import type { LayoutTrayModel } from "./LayoutTrayModel.svelte";

    /** What a layout is made of: presets to start from, components and actions to drag onto an edge or click to add. */
    let { editor, model }: { editor: LayoutEditorSession; model: LayoutTrayModel } = $props();

    const { grid, status } = $derived(model);
</script>

<section>
    <h3>{LayoutEditorText.presets}</h3>
    <div
        class="layout-tray-presets"
        style:grid-template-columns="repeat({grid.presets(model.presets.cards.length)}, minmax(0, 1fr))"
    >
        {#each model.presets.cards as card (card.title)}
            <button
                type="button"
                class={["layout-tray-preset", card.isChosen && "chosen"]}
                aria-pressed={card.isChosen}
                title={card.note}
                onclick={() => void editor.make([card.choosing])}
            >
                <span class="layout-tray-well"><WindowLayoutPicture {card} /></span>
                <span class="layout-tray-name">{card.title}</span>
            </button>
        {/each}
    </div>
</section>
<section>
    <h3>
        {LayoutEditorText.components}
        <span class={["layout-tray-status", status.isProblem && "refused"]} role="status">
            {#if status.symbol}<SymbolIcon name={status.symbol} size={13} />{/if}
            {status.text}
        </span>
    </h3>
    <div class="layout-tray-groups">
        {#each grid.rows(model.groups) as row, index (index)}
            <div class="layout-tray-row">
                {#each row as { group, columns } (group.name)}
                    <div>
                        <h4>{group.title}</h4>
                        <div class="layout-tray-tiles" style:grid-template-columns="repeat({columns}, max-content)">
                            {#each group.members as kind (kind.name)}
                                <LayoutComponentTile {editor} {model} {kind} width={grid.tileWidth} />
                            {/each}
                        </div>
                    </div>
                {/each}
            </div>
        {/each}
    </div>
</section>
<section>
    <h3>
        {LayoutEditorText.actions}
        <button
            type="button"
            class="layout-tray-shelf layout-material"
            aria-haspopup="menu"
            aria-label="Show {model.shelf.title}"
            onclick={(event) => model.openShelves(event.currentTarget)}
        >
            <SymbolIcon name={model.shelf.symbol} size={15} />
            {model.shelf.title}
            <SymbolIcon name="chevron.up.chevron.down" size={11} />
        </button>
        <label class="layout-tray-search">
            <SymbolIcon name="magnifyingglass" role={glyphs.compactControl} size={14} />
            <input
                type="search"
                placeholder={LayoutEditorText.searchActions}
                aria-label={LayoutEditorText.searchActions}
                bind:value={editor.search}
            />
        </label>
    </h3>
    {#each model.sections as { section, actions } (section.name)}
        <div class="layout-tray-section">
            <h4>{section.title}</h4>
            <div class="layout-tray-actions" style:grid-template-columns="repeat({grid.actions}, minmax(0, 1fr))">
                {#each actions as { command, placedId } (command.name)}
                    <button
                        type="button"
                        class={["layout-tray-action", placedId && "used"]}
                        title={placedId ? LayoutEditorText.inLayout : command.title}
                        onpointerdown={(event) => model.pressAction(event, command, placedId)}
                        onclick={(event) => model.clickAction(event, command, placedId)}
                    >
                        <span class="layout-tray-plate">
                            <SymbolIcon name={editor.contents.symbol(command)} size={18} />
                            {#if placedId}
                                <i class="layout-editor-check">
                                    <SymbolIcon name="checkmark" size={10} strokeWidth={3.5} />
                                </i>
                            {/if}
                        </span>
                        <span class="layout-tray-name">{LayoutEditorText.action(command)}</span>
                    </button>
                {/each}
            </div>
        </div>
    {:else}
        <p class="layout-tray-empty">{LayoutEditorText.noActions}</p>
    {/each}
</section>

<script lang="ts">
    import { LayoutPieceKind } from "@crest/contracts";

    import { CommandTooltip } from "../../../keys/CommandTooltip.svelte";
    import { SpaceSymbolArtwork } from "../../../spaces/SpaceIdentity";
    import SymbolIcon from "../../../SymbolIcon.svelte";
    import Popover from "../../pickers/Popover.svelte";
    import { RovingFocus } from "../../RovingFocus";
    import type { LayoutPieceProps } from "../LayoutPieceProps";
    import { SpaceSelectorModel } from "../SpaceSelectorModel.svelte";

    /**
     * The shown Space as a field in the address field's shape, or its crest
     * alone where there is no room, which opens a list of every Space to pick
     * from, as the Mac's `BrowserLayoutSpaceSelector`.
     */
    let { form, pieces }: LayoutPieceProps = $props();

    const model = new SpaceSelectorModel({
        get form() {
            return form;
        },
        get pieces() {
            return pieces;
        },
    });
    const shown = $derived(pieces.space.settings);
    const { title } = LayoutPieceKind.spaceSelector;
</script>

<button
    bind:this={model.button}
    bind:clientWidth={model.width}
    type="button"
    class={["space-selector", model.showsName && "named", model.anchor && "open"]}
    aria-label={title}
    {...{ "aria-description": shown.name }}
    aria-haspopup="dialog"
    aria-expanded={model.anchor !== null}
    onclick={() => model.toggle()}
    oncontextmenu={(event) => pieces.openSpaceMenu(pieces.space.id, event)}
    {@attach CommandTooltip.of(() => ({ title }))}
>
    <SpaceSymbolArtwork
        symbol={shown.symbol}
        branding={shown.look}
        paint={shown.paint}
        locked={shown.requiresAuthentication}
        size={20}
        lockSize={5}
    />
    {#if model.showsName}
        <span class="space-selector-name">{shown.name}</span>
        <SymbolIcon name="chevron.up.chevron.down" size={11} />
    {/if}
</button>
{#if model.anchor}
    <Popover anchor={model.anchor} label={title} edge="bottom" ignore={model.button} onClose={() => model.close()}>
        <div
            class="space-selector-list"
            role="listbox"
            aria-label={title}
            style:min-width="{Math.max(200, model.anchor.width)}px"
            {@attach RovingFocus.options.attach()}
        >
            {#each pieces.projection.spaces as space (space.id)}
                {@const { name, look, paint, symbol, requiresAuthentication: locked } = space.settings}
                <button
                    type="button"
                    class={["space-selector-row", SpaceSelectorModel.isSubSpace(space) && "sub-space"]}
                    role="option"
                    tabindex="-1"
                    aria-selected={space.id === pieces.space.id}
                    onclick={() => model.pick(space)}
                    {@attach space.id === pieces.space.id && ((row) => row.scrollIntoView({ block: "nearest" }))}
                >
                    <SpaceSymbolArtwork {symbol} branding={look} {paint} {locked} size={18} lockSize={5} />
                    <span class="space-selector-name">{name}</span>
                </button>
            {/each}
        </div>
    </Popover>
{/if}

<style>
    .space-selector {
        display: flex;
        align-items: center;
        justify-content: center;
        width: 100%;
        height: 30px;
        border: 0;
        border-radius: var(--crest-radius-compact);
        background: transparent;
        color: var(--fg);
    }

    .space-selector:is(:hover, .open) {
        background: rgb(var(--primary-rgb) / var(--crest-opacity-hover));
    }

    .space-selector.named {
        height: var(--crest-layout-address-field-height);
        gap: var(--crest-space-small);
        padding-inline: 10px 11px;
        border-radius: calc(var(--crest-radius-control) + var(--crest-space-extraExtraSmall));
        background: var(--field);
    }

    .space-selector-name {
        flex: 1;
        min-width: 0;
        overflow: hidden;
        font-size: 12px;
        font-weight: 600;
        text-align: start;
        text-overflow: ellipsis;
        white-space: nowrap;
    }

    .space-selector > :global(svg:last-child) {
        color: var(--fg-secondary);
    }

    .space-selector-list {
        box-sizing: border-box;
        display: flex;
        flex-direction: column;
        gap: 2px;
        max-height: 320px;
        padding: var(--crest-space-extraSmall);
        overflow-y: auto;
    }

    .space-selector-row {
        flex: none;
        display: flex;
        align-items: center;
        gap: 10px;
        height: 32px;
        padding-inline: 5px var(--crest-space-small);
        border: 0;
        border-radius: var(--crest-radius-compact);
        background: transparent;
        color: var(--prompt-ink);
    }

    .space-selector-row.sub-space {
        padding-inline-start: 19px;
    }

    .space-selector-row:is(:hover, :focus-visible) {
        background: color-mix(in srgb, var(--prompt-ink) calc(var(--crest-opacity-hover) * 100%), transparent);
    }

    .space-selector-row[aria-selected="true"] {
        background: color-mix(in srgb, var(--prompt-ink) calc(var(--crest-opacity-selection) * 100%), transparent);
    }
</style>

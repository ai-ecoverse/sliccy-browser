<script lang="ts">
    import { type Snippet, untrack } from "svelte";

    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import ChromeButton from "../../shell/ChromeButton.svelte";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import Popover from "../../shell/pickers/Popover.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { UtilityListModel } from "../UtilityListModel.svelte";
    import type { UtilityPresentation } from "../UtilityPresentation.svelte";
    import LibraryCalendar from "./LibraryCalendar.svelte";
    import LibraryFilterChip from "./LibraryFilterChip.svelte";
    import { LibraryFiltersModel } from "./LibraryFiltersModel.svelte";

    /**
     * BrowserLibraryFilters: Filters with its plus, which opens the flyout
     * under it, Clear and the layout switch, then the view's filters as chips
     * that wrap. The flyout wears Site Controls' cards and rows, hangs below
     * what opened it, and is as tall as its page.
     */
    let {
        session,
        list,
        presentation,
    }: { session: Session; list: UtilityListModel; presentation: UtilityPresentation } = $props();
    const model = untrack(() => new LibraryFiltersModel(session, list, presentation));
</script>

{#snippet row(title: string, symbol: string, accent: boolean, onClick: () => void, trailing: Snippet)}
    <button type="button" class="site-control-row" onclick={onClick}>
        <span class={["row-symbol", accent && "accent"]}><SymbolIcon name={symbol} role={glyphs.row} /></span>
        <span class="row-title">{title}</span>
        {@render trailing()}
    </button>
{/snippet}

{#snippet chevron(value: string | null)}
    {#if value}<span class="row-value">{value}</span>{/if}
    <span class="row-chevron"><SymbolIcon name="chevron.right" role={glyphs.badge} /></span>
{/snippet}

{#snippet check(applied: boolean)}
    {#if applied}<span class="row-check" role="img" aria-label={LibraryFiltersModel.applied}>
            <SymbolIcon name="checkmark" role={glyphs.badge} />
        </span>{/if}
{/snippet}

{#snippet typedMark()}
    <span class="row-chevron"><SymbolIcon name="return" role={glyphs.badge} /></span>
{/snippet}

<div class="library-controls">
    <button
        type="button"
        class="chrome-button library-add"
        aria-label={model.filterLabel}
        data-testid="library-filters-add"
        onclick={(event) => model.open(event.currentTarget)}
        {@attach ChromeButtonPress.surface}
        {@attach CommandTooltip.of(() => ({ title: LibraryFiltersModel.add }))}
    >
        <span class="heading">{LibraryFiltersModel.filters}</span><SymbolIcon name="plus.circle" size={14} />
    </button>
    <div class="spacer"></div>
    {#if model.count}
        <button
            type="button"
            class="chrome-button library-clear"
            aria-label={model.clearTitle}
            onclick={(event) => model.confirm(event.currentTarget)}
            {@attach ChromeButtonPress.surface}
            {@attach CommandTooltip.of(() => ({ title: model.clearHelp }))}
        >
            <SymbolIcon name="trash" size={13} /><span>{model.clearTitle}</span>
        </button>
    {/if}
    <ChromeButton
        symbol={model.nextLayout.symbol}
        label={model.nextLayout.showTitle}
        size={14}
        onClick={() => model.switchLayout()}
    />
</div>
{#if model.chips.length}
    <div class="library-chips">
        {#each model.chips as chip (chip)}
            <LibraryFilterChip {model} {chip} />
        {/each}
        {#if model.hasSeveral}
            <button
                class="chrome-button library-reset"
                type="button"
                aria-label={LibraryFiltersModel.resetFilters}
                onclick={() => model.reset()}
                {@attach ChromeButtonPress.surface}
            >
                {LibraryFiltersModel.reset}
            </button>
        {/if}
    </div>
{/if}

{#if model.anchor}
    <Popover anchor={model.anchor} edge="bottom" label={model.filterLabel} onClose={() => model.close()}>
        {#if model.review}
            <div class="library-flyout-panel" role="alertdialog" aria-label={model.review.title}>
                <div class="library-flyout-header">
                    <div class="titles">
                        <span class="site-control-title">{model.review.title}</span>
                        {#if model.review.scope}<span class="site-control-host">{model.review.scope}</span>{/if}
                    </div>
                </div>
                <div class="site-control-card review-lines">
                    {#each model.review.lines as line (line)}<p>{line}</p>{/each}
                </div>
                <div class="review-actions">
                    <button
                        type="button"
                        class="chrome-button"
                        onclick={() => model.close()}
                        {@attach ChromeButtonPress.surface}
                    >
                        {LibraryFiltersModel.cancel}
                    </button>
                    <button
                        type="button"
                        class="chrome-button destructive"
                        onclick={() => model.clear()}
                        {@attach ChromeButtonPress.surface}
                    >
                        {LibraryFiltersModel.clear}
                        {model.review.count}
                    </button>
                </div>
            </div>
        {:else}
            <div class="library-flyout-panel">
                <div class="library-flyout-header">
                    {#if model.field}
                        <button
                            type="button"
                            class="round back"
                            aria-label={LibraryFiltersModel.back}
                            data-testid="library-filter-back"
                            onclick={() => model.back()}
                            {@attach CommandTooltip.of(() => ({ title: LibraryFiltersModel.back }))}
                        >
                            <SymbolIcon name="chevron.left" role={glyphs.compactControl} />
                        </button>
                    {/if}
                    <div class="titles">
                        <span class="site-control-title">{model.pageTitle}</span>
                        {#if model.pageSubtitle}<span class="site-control-host">{model.pageSubtitle}</span>{/if}
                    </div>
                    {#if model.showsRange}
                        <button
                            type="button"
                            class="round apply"
                            aria-label={LibraryFiltersModel.applyRange}
                            data-testid="library-filter-apply-range"
                            disabled={!model.canApplyRange}
                            onclick={() => model.applyRange()}
                            {@attach CommandTooltip.of(() => ({ title: LibraryFiltersModel.applyRange }))}
                        >
                            <SymbolIcon name="checkmark" role={glyphs.compactControl} />
                        </button>
                    {/if}
                </div>
                {#if model.showsRange}
                    <div class="site-control-card rows">
                        <LibraryCalendar calendar={model.calendar} />
                    </div>
                {:else if model.field}
                    {#if model.canExclude}
                        <div class="mode" role="group" aria-label={model.field.label}>
                            <button
                                type="button"
                                class={["chrome-button", !model.excluded && "chosen"]}
                                aria-pressed={!model.excluded}
                                onclick={() => model.setExcluded(false)}
                                {@attach ChromeButtonPress.surface}
                            >
                                {LibraryFiltersModel.include}
                            </button>
                            <button
                                type="button"
                                class={["chrome-button", model.excluded && "chosen"]}
                                aria-pressed={model.excluded}
                                onclick={() => model.setExcluded(true)}
                                {@attach ChromeButtonPress.surface}
                            >
                                {LibraryFiltersModel.exclude}
                            </button>
                        </div>
                    {/if}
                    {#if model.acceptsText}
                        <form class="entry" onsubmit={(event) => model.submit(event)}>
                            <SymbolIcon name="magnifyingglass" size={13} />
                            <input
                                type="text"
                                aria-label={model.field.label}
                                placeholder={model.field.label}
                                bind:value={model.value}
                                autocomplete="off"
                                spellcheck="false"
                                {@attach LibraryFiltersModel.focus}
                            />
                        </form>
                    {/if}
                    {#if model.options.length}
                        <div class="site-control-card rows options">
                            {#each model.options as option (`${option.typed}-${option.title}`)}
                                {#snippet mark()}
                                    {#if option.typed}{@render typedMark()}{:else}{@render check(option.applied)}{/if}
                                {/snippet}
                                {@render row(
                                    option.title,
                                    option.symbol,
                                    option.typed,
                                    () => model.add(option.chip),
                                    mark,
                                )}
                            {/each}
                        </div>
                    {/if}
                    {#if model.field.offersRange}
                        <div class="site-control-card rows">
                            {#snippet rangeValue()}{@render chevron(model.customRangeValue)}{/snippet}
                            {@render row(
                                LibraryFiltersModel.customRange,
                                "calendar.badge.clock",
                                model.customRangeValue !== null,
                                () => model.showRange(),
                                rangeValue,
                            )}
                        </div>
                    {/if}
                {:else}
                    {#each model.fieldGroups as group, index (index)}
                        <div class="site-control-card rows">
                            {#each group as field (field.name)}
                                {#snippet fieldValue()}{@render chevron(model.fieldValue(field))}{/snippet}
                                {@render row(
                                    field.label,
                                    field.symbol,
                                    model.applies(field),
                                    () => model.choose(field),
                                    fieldValue,
                                )}
                            {/each}
                        </div>
                    {/each}
                {/if}
            </div>
        {/if}
    </Popover>
{/if}

<style>
    .library-controls,
    .library-chips {
        display: flex;
        align-items: center;
        flex: none;
        margin-block-start: var(--crest-space-small);
        font: var(--crest-type-note);
    }

    .library-controls {
        gap: var(--crest-space-extraExtraSmall);
        container-type: inline-size;
    }

    .library-chips {
        flex-wrap: wrap;
        gap: var(--crest-space-extraSmall);
        max-height: 100px;
        overflow-y: auto;
        font-weight: 500;
    }

    .spacer {
        flex: 1;
    }

    .library-controls .chrome-button,
    .library-reset {
        display: flex;
        align-items: center;
        gap: var(--crest-space-extraSmall);
        width: auto;
        min-width: var(--crest-sidebar-pointer-target);
        padding-inline: var(--crest-space-small);
        border-radius: 999px;
        font: inherit;
        white-space: nowrap;
    }

    .heading {
        font-weight: 600;
    }

    .library-clear,
    .library-reset {
        color: var(--fg-secondary);
    }

    .library-reset {
        height: var(--crest-sidebar-pointer-target);
    }

    @container (width < 235px) {
        .library-clear span {
            display: none;
        }
    }

    /* SiteControlsMetrics.popover: every card the same gap apart, a row's
       surface just inside its card, and its text as far in on every card. */
    .library-flyout-panel {
        --site-control-gap: calc(var(--crest-space-small) + var(--crest-space-extraExtraSmall));
        --site-control-card-inset: var(--crest-space-extraSmall);
        --site-control-card-padding: calc(var(--site-control-card-inset) + var(--crest-space-small));
        --site-control-row-radius: calc(var(--crest-radius-control) - var(--site-control-card-inset));
        display: flex;
        flex-direction: column;
        gap: var(--site-control-gap);
        width: min(300px, calc(100dvw - 2 * var(--crest-space-small)));
        padding: var(--crest-space-large);
        color: var(--prompt-ink);
    }

    /* A page's title centred over its cards, with Back and Apply round at its corners. */
    .library-flyout-header {
        position: relative;
        display: flex;
        align-items: center;
        justify-content: center;
        min-height: 30px;
        margin-block-end: var(--crest-space-extraSmall);
    }

    .titles {
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: 1px;
        min-width: 0;
        max-width: 100%;
        padding-inline: 38px;
        text-align: center;
    }

    .round {
        position: absolute;
        width: 28px;
        height: 28px;
        display: grid;
        place-items: center;
        border-radius: 50%;
        background: var(--site-tile);
        color: var(--prompt-ink);
    }

    .round:hover:enabled {
        background: linear-gradient(var(--site-tile-hover), var(--site-tile-hover)), var(--site-tile);
    }

    .round:disabled {
        opacity: var(--crest-opacity-disabled);
    }

    .back {
        inset-inline-start: 0;
    }

    .apply {
        inset-inline-end: 0;
        background: var(--site-accent-fill);
        color: white;
    }

    .apply:hover:enabled {
        background:
            linear-gradient(
                rgb(255 255 255 / var(--crest-opacity-hover)),
                rgb(255 255 255 / var(--crest-opacity-hover))
            ),
            var(--site-accent-fill);
    }

    .row-symbol,
    .row-chevron,
    .row-check {
        flex: none;
        display: grid;
        place-items: center;
    }

    .row-symbol.accent,
    .row-check {
        color: var(--site-accent);
    }

    .row-title {
        flex: 1;
        min-width: 0;
        overflow: hidden;
        white-space: nowrap;
        text-overflow: ellipsis;
    }

    .row-value {
        max-width: 50%;
        overflow: hidden;
        white-space: nowrap;
        text-overflow: ellipsis;
        color: var(--prompt-ink-secondary);
        font: var(--crest-type-note);
    }

    .row-chevron {
        color: var(--prompt-ink-secondary);
    }

    /* A long list scrolls inside its card, which keeps its corners, under
       the engine's thin overlay bar, as Site Controls' lists do. */
    .options {
        max-height: 300px;
        overflow-y: auto;
        overscroll-behavior: contain;
        scrollbar-width: thin;
    }

    .mode {
        display: flex;
        padding: 2px;
        border-radius: var(--crest-radius-compact);
        background: var(--site-tile);
    }

    .mode .chrome-button {
        flex: 1;
        width: auto;
        height: 24px;
        border-radius: calc(var(--crest-radius-compact) - 2px);
        color: var(--prompt-ink);
        font: var(--crest-type-note);
    }

    .mode .chosen {
        background: var(--prompt-surface);
        box-shadow:
            0 0 0 0.5px var(--prompt-border),
            0 1px 2px rgb(0 0 0 / 0.12);
        font-weight: 600;
    }

    .entry {
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
        height: 30px;
        padding-inline: var(--crest-space-small);
        border-radius: var(--crest-radius-control);
        background: var(--site-tile);
        color: var(--prompt-ink-secondary);
    }

    .entry:focus-within {
        box-shadow: 0 0 0 2px var(--site-accent-fill);
    }

    .entry input {
        flex: 1;
        min-width: 0;
        border: 0;
        outline: none;
        background: transparent;
        color: var(--prompt-ink);
        font: var(--crest-type-body);
    }

    .review-lines {
        display: flex;
        flex-direction: column;
        gap: var(--crest-space-extraSmall);
        padding: var(--site-control-card-padding);
        font: var(--crest-type-note);
    }

    .review-lines p {
        margin: 0;
        overflow-wrap: anywhere;
    }

    .review-actions {
        display: flex;
        gap: var(--crest-space-small);
    }

    .review-actions .chrome-button {
        flex: 1;
        width: auto;
        height: 28px;
        border-radius: 999px;
        background: var(--site-tile);
        color: var(--prompt-ink);
        font: var(--crest-type-body);
    }

    .review-actions .destructive {
        color: var(--site-danger);
        font-weight: 600;
    }
</style>

<script lang="ts">
    import type { BrowserCommand } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";

    /**
     * A toggle tile, as the Mac's `SiteControlsToggleTile` draws one: its
     * symbol in a circle that fills Crest blue while it is on, its title over
     * its state, and an optional chevron past a hairline into its page.
     * Pressing the tile toggles it; one that cannot toggle now dims, and its
     * chevron still opens its page. A wide tile spans Site Controls.
     */
    let {
        title,
        command,
        symbol,
        isOn,
        state,
        enabled,
        wide = false,
        more,
        onToggle,
    }: {
        title: string;
        /** The command that toggles the same, whose keys the tile's tooltip shows. */
        command: BrowserCommand;
        symbol: string;
        isOn: boolean;
        state: string;
        enabled: boolean;
        wide?: boolean;
        /** The chevron's name, the page it opens for focus to return to, and what opens it. */
        more?: { readonly label: string; readonly page: string; readonly open: () => void };
        onToggle: () => void;
    } = $props();
</script>

<div class={["site-control-card", "toggle-tile", wide && "wide"]}>
    <button
        type="button"
        class="toggle"
        aria-label={title}
        aria-pressed={isOn}
        {...{ "aria-description": state }}
        disabled={!enabled}
        onclick={onToggle}
        {@attach CommandTooltip.of(() => ({ command, title }))}
    >
        <span class={["symbol", isOn && "on"]} aria-hidden="true">
            <SymbolIcon name={symbol} role={glyphs.compactControl} />
        </span>
        <span class="titles">
            <span class="title">{title}</span>
            <span class="state">{state}</span>
        </span>
    </button>
    {#if more}
        <span class="hairline" aria-hidden="true"></span>
        <button
            type="button"
            class="site-control-options"
            aria-label={more.label}
            data-site-page={more.page}
            onclick={more.open}
            {@attach CommandTooltip.of(() => ({ title: more.label }))}
        >
            <SymbolIcon name="chevron.right" role={glyphs.badge} />
        </button>
    {/if}
</div>

<style>
    .toggle-tile {
        display: flex;
        align-items: center;
        min-width: 0;
        min-height: var(--crest-layout-site-controls-toggle-height);
    }

    /* The Mac's crestHoverSurface: the whole card answers the pointer. */
    .toggle-tile:hover {
        background: var(--site-tile-hover);
    }

    .toggle {
        display: flex;
        flex: 1;
        align-items: center;
        gap: calc(var(--crest-space-small) + var(--crest-space-extraExtraSmall));
        min-width: 0;
        align-self: stretch;
        padding-inline: calc(var(--site-control-card-padding) - var(--crest-space-extraSmall));
        border-radius: inherit;
        text-align: start;
    }

    .toggle:disabled {
        opacity: var(--crest-opacity-disabled);
    }

    .symbol {
        display: grid;
        flex: none;
        place-items: center;
        width: var(--crest-layout-site-controls-toggle-symbol);
        height: var(--crest-layout-site-controls-toggle-symbol);
        border-radius: 50%;
        background: var(--site-tile);
        color: var(--prompt-ink);
    }

    .symbol.on {
        background: var(--site-accent-fill);
        color: white;
    }

    .titles {
        display: flex;
        flex-direction: column;
        min-width: 0;
    }

    .title,
    .state {
        overflow: hidden;
        white-space: nowrap;
        text-overflow: ellipsis;
    }

    .title {
        font: var(--crest-type-label);
    }

    .state {
        color: var(--prompt-ink-secondary);
        font: var(--crest-type-metadata);
    }

    [aria-pressed="true"] .state {
        color: var(--site-accent);
    }

    .hairline {
        flex: none;
        width: var(--crest-layout-hairline);
        height: 50%;
        background: var(--prompt-border);
    }

    /* CrestChromeButtonStyle at the row radius, its hover laid over the card's. */
    .site-control-options {
        display: grid;
        flex: none;
        place-items: center;
        width: 28px;
        align-self: stretch;
        margin: var(--site-control-card-inset);
        border-radius: var(--site-control-row-radius);
        color: var(--prompt-ink-secondary);
    }

    @media (forced-colors: active) {
        .symbol.on {
            background: Highlight;
            color: HighlightText;
        }
    }
</style>

<script lang="ts">
    import type { Snippet } from "svelte";

    import type { BrowserCommand } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandKeys } from "../../keys/CommandKeys.svelte";
    import KeyCaps from "../../keys/KeyCaps.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";

    /** A row on a Site Controls card, as the Mac's `SiteControlsRow`: its symbol, title, value and page chevron. */
    let {
        title,
        symbol,
        subtitle,
        value,
        command,
        keysActHere = true,
        page,
        inactive = false,
        onClick,
        trailing,
    }: {
        title: string;
        symbol: string;
        subtitle?: string | null;
        value?: string | null;
        /** The command the row runs, whose keys it shows at its end. */
        command?: BrowserCommand | null;
        /** Whether those keys do the same as the row now. */
        keysActHere?: boolean;
        page?: string;
        inactive?: boolean;
        onClick?: () => void;
        trailing?: Snippet;
    } = $props();

    const keys = $derived(CommandKeys.shared.of(keysActHere ? (command ?? null) : null));
</script>

{#snippet face()}
    <SymbolIcon name={symbol} role={glyphs.row} />
    <span class="words">
        <span>{title}</span>
        {#if subtitle}<small>{subtitle}</small>{/if}
    </span>
    {#if value}<span class="value">{value}</span>{/if}
    {#if keys.caps.length > 0}<span class="keys"><KeyCaps caps={keys.caps} quiet /></span>{/if}
    {#if page}<SymbolIcon name="chevron.right" role={glyphs.badge} />{/if}
{/snippet}

{#if onClick}
    <button
        type="button"
        class="site-control-row"
        data-site-page={page}
        aria-keyshortcuts={keys.announced}
        disabled={inactive}
        onclick={onClick}
    >
        {@render face()}
    </button>
{:else}
    <div class="site-control-row">
        {@render face()}
        {@render trailing?.()}
    </div>
{/if}

<style>
    .words {
        display: flex;
        flex-direction: column;
        flex: 1;
        min-width: 0;
        overflow-wrap: anywhere;
    }

    small,
    .value {
        color: var(--prompt-ink-secondary);
        font: var(--crest-type-note);
    }

    small {
        font: var(--crest-type-metadata);
    }

    .value {
        text-align: end;
    }

    .keys {
        flex: none;
        color: var(--prompt-ink-secondary);
    }
</style>

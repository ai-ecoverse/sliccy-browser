<script lang="ts">
    import type { PaletteRankedRow, TabState } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../../SymbolIcon.svelte";
    import { TabIconImages } from "../../TabIconImages";
    import { TabIconPresentation } from "../../TabIconPresentation.svelte";
    import ProviderIcon from "./ProviderIcon.svelte";

    let { ranked, tabs, size }: { ranked: PaletteRankedRow; tabs: readonly TabState[]; size?: number } = $props();

    const row = $derived(ranked.row);
    const faviconSize = $derived(size ?? glyphs.paletteFavicon.size);
    const intentSize = $derived(size ?? (ranked.isProminent ? glyphs.paletteIntent.size : undefined));

    /** A tab row wears its tab's icon; a provider row the provider's; any other its symbol. */
    const tab = $derived(row.tabId ? tabs.find((candidate) => candidate.id === row.tabId) : undefined);
    const icon = $derived(row.tabId ? TabIconImages.cached(row.tabId) : null);
</script>

{#if icon}
    <img src={icon} width={faviconSize} height={faviconSize} alt="" />
{:else if row.provider}
    <ProviderIcon provider={row.provider} size={intentSize ?? faviconSize} />
{:else}
    <SymbolIcon
        name={tab ? TabIconPresentation.symbolOf(tab) : row.symbol}
        size={intentSize ?? glyphs.paletteResult.size}
    />
{/if}

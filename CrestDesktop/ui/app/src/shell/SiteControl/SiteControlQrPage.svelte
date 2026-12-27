<script lang="ts">
    import { BrowserCommand, type CopiedLink, SiteControlAction } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { PageQrCode } from "./PageQrCode";

    /**
     * The page's address as a code another device's camera reads, as the
     * Mac's `SiteControlsQRCodePage` shows it: the address Super Copy hands
     * out, drawn on white, with Copy Link beneath it, under a header that
     * goes back to the controls.
     */
    let {
        link,
        host,
        onBack,
        onCopy,
        keysActHere,
    }: {
        link: CopiedLink;
        host: string | null;
        onBack: () => void;
        onCopy: () => void;
        /** Whether Copy Page Link's keys copy this page's link. */
        keysActHere: boolean;
    } = $props();

    const code = $derived(PageQrCode.of(link.cleanedUrl));
</script>

<div class="subpage-header">
    <button
        type="button"
        class="back"
        data-site-back
        aria-label="Back"
        onclick={onBack}
        {@attach CommandTooltip.of(() => ({ title: "Back" }))}
    >
        <SymbolIcon name="chevron.left" role={glyphs.compactControl} />
    </button>
    <div class="titles">
        <span class="site-control-title">QR Code</span>
        {#if host}<span class="site-control-host">{host}</span>{/if}
    </div>
</div>
<div class="qr">
    {#if code}
        <div class="card">
            <svg
                viewBox="-4 -4 {code.size + 8} {code.size + 8}"
                width="180"
                height="180"
                role="img"
                aria-label="QR code for {host ?? link.cleanedUrl}"
                shape-rendering="crispEdges"
            >
                <path d={code.path} fill="currentColor" />
            </svg>
        </div>
        <button
            type="button"
            class="text-button"
            onclick={onCopy}
            {@attach CommandTooltip.of(() => ({
                command: BrowserCommand.copyPageLink,
                title: SiteControlAction.copyLink.title,
                showsKeys: keysActHere,
            }))}
        >
            {SiteControlAction.copyLink.title}
        </button>
    {:else}
        <p class="empty">This page has no address to share.</p>
    {/if}
</div>

<style>
    .subpage-header {
        position: relative;
        display: flex;
        align-items: center;
        justify-content: center;
        min-height: 28px;
    }

    .back {
        position: absolute;
        inset-inline-start: 0;
        width: 26px;
        height: 26px;
        display: grid;
        place-items: center;
        border-radius: 50%;
        background: var(--site-tile);
        color: var(--prompt-ink);
    }

    .back:hover {
        background: linear-gradient(var(--site-tile-hover), var(--site-tile-hover)), var(--site-tile);
    }

    .titles {
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: 1px;
        min-width: 0;
        max-width: 100%;
        padding-inline: 34px;
        text-align: center;
    }

    .qr {
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: var(--crest-space-medium);
        padding-top: var(--crest-space-small);
    }

    .card {
        display: grid;
        place-items: center;
        padding: var(--crest-space-medium);
        border-radius: var(--crest-radius-control);
        forced-color-adjust: none;
        background: rgb(var(--crest-qr-surface-light));
        color: rgb(var(--crest-qr-ink-light));
    }

    .card svg {
        display: block;
    }

    .text-button {
        padding: 2px 8px;
        min-height: 22px;
        border-radius: var(--crest-radius-compact);
        font: var(--crest-type-label);
        color: var(--site-accent);
    }

    .text-button:hover {
        background: var(--site-tile);
    }

    .text-button:active {
        background: var(--site-tile-hover);
    }

    .empty {
        margin: 0;
        font: var(--crest-type-note);
        color: var(--prompt-ink-secondary);
        text-align: center;
    }
</style>

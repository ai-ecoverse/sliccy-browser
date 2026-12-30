<script lang="ts">
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { WaitingPermission } from "../prompts/WaitingPermission";

    /**
     * A site's permission request waiting under Site Controls' header, as the
     * Mac's `SiteControlsWaitingItem` draws one (lines 105-142): what the site
     * asks beside the core's symbol, the site and the site it asks from inside,
     * Deny and Allow named in full for assistive technologies, and the switch
     * that remembers the answer in the Space. Nothing in it is the default, so
     * no key grants it.
     */
    let { waiting }: { waiting: WaitingPermission } = $props();
</script>

<div class="site-permission-request" role="group" aria-label={waiting.title} data-prompt-id={waiting.promptId}>
    <div class="spoken-status" role="alert" {@attach (element) => waiting.speak(element)}></div>
    <div class="site-permission-row">
        <div class="site-permission-copy">
            <span class="symbol" aria-hidden="true">
                <SymbolIcon name={waiting.symbol} role={glyphs.compactControl} />
            </span>
            <span class="site-permission-words">
                <span class="site-permission-title">{waiting.title}</span>
                {#each waiting.details as detail, index (index)}
                    <span class="site-permission-detail">{detail}</span>
                {/each}
            </span>
        </div>
        <div class="site-permission-actions">
            {#each waiting.buttons as button, index (index)}
                <button
                    type="button"
                    class={["setup-button", "site-permission-answer", button.isProminent && "primary"]}
                    aria-label={button.accessibilityTitle ?? undefined}
                    onpointerdown={(event) => waiting.beginPress(event)}
                    onpointerup={(event) => waiting.finishPress(event, button)}
                    onpointercancel={() => waiting.cancelPress()}
                    onclick={(event) => waiting.activate(event, button)}
                >
                    {button.title}
                </button>
            {/each}
        </div>
    </div>
    <label class="site-permission-remember">
        <input type="checkbox" role="switch" bind:checked={waiting.choice.remembers} />
        {waiting.rememberLabel}
    </label>
</div>

<style>
    /* The Mac's SiteControlsWaitingItem: a card, its symbol in a Crest blue circle. */
    .site-permission-request {
        display: flex;
        flex-direction: column;
        justify-content: center;
        gap: calc(var(--crest-space-small) - var(--crest-space-extraExtraSmall));
        padding: calc(var(--crest-space-small) + var(--crest-space-extraExtraSmall))
            calc(var(--site-control-card-padding) - var(--crest-space-extraSmall));
        border-radius: var(--crest-radius-control);
        background: var(--site-tile);
        font: var(--crest-type-note);
    }

    .symbol {
        display: grid;
        place-items: center;
        width: var(--crest-layout-site-controls-toggle-symbol);
        height: var(--crest-layout-site-controls-toggle-symbol);
        border-radius: 50%;
        background: var(--site-accent-fill);
        color: white;
    }

    .site-permission-row {
        display: flex;
        flex-wrap: wrap;
        align-items: center;
        gap: 5px calc(var(--crest-space-small) + 1px);
        color: var(--prompt-ink-secondary);
    }

    .site-permission-copy {
        display: grid;
        grid-template-columns: var(--crest-layout-site-controls-toggle-symbol) minmax(0, 1fr);
        align-items: center;
        gap: calc(var(--crest-space-small) + var(--crest-space-extraExtraSmall));
        flex: 1 0 max-content;
        max-width: 100%;
    }

    .site-permission-words {
        display: flex;
        flex-direction: column;
        gap: 1px;
        overflow-wrap: anywhere;
    }

    .site-permission-title {
        color: var(--prompt-ink);
        font-weight: 600;
    }

    .site-permission-actions {
        display: flex;
        flex: none;
        gap: calc(var(--crest-space-small) + 1px);
        margin-inline-start: auto;
    }

    .site-permission-remember {
        display: flex;
        align-items: center;
        gap: 6px;
        padding-inline-start: calc(
            var(--crest-layout-site-controls-toggle-symbol) + var(--crest-space-small) +
                var(--crest-space-extraExtraSmall)
        );
    }
</style>

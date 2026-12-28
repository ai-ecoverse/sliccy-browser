<script lang="ts">
    import { BrowserCommand, DesignGlyph } from "@crest/contracts";

    import { Presence } from "../../animation/Presence";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { PageFailureModel } from "./PageFailureModel.svelte";
    import type { PageFailureSubject } from "./PageFailureSubject";

    /**
     * What a page card shows in place of a page whose navigation failed or
     * whose engine stopped, as the Mac's `BrowserWebPageFailureOverlay` shows
     * `BrowserNavigationFailureView`. Another Space's passing card draws it
     * still.
     */
    let {
        subject,
        passive,
        keysActHere,
        element = $bindable(),
    }: {
        subject: PageFailureSubject;
        passive: boolean;
        /** Whether the window's keys act on the page that failed. */
        keysActHere: boolean;
        element?: HTMLElement;
    } = $props();

    const model = new PageFailureModel({
        get subject() {
            return subject;
        },
    });
</script>

<div
    class="page-failure"
    bind:this={element}
    data-testid="navigation-failure"
    inert={passive}
    out:Presence.transition|global={model.handoffMotion(passive)}
>
    <div class="content">
        <div class="status-icon" aria-hidden="true">
            <SymbolIcon name={model.symbol} size={DesignGlyph.failureStatus.size} strokeWidth={2} />
        </div>
        <div class="headline" role="alert">
            <h1 class="title">{model.title}</h1>
            <p class="message">{model.message}</p>
            <p class="code" aria-label={model.codeLabel}>{model.code}</p>
        </div>
        <section class="card suggestions">
            <h2 class="card-title">{model.suggestionsTitle}</h2>
            {#each model.suggestions as suggestion (suggestion)}
                <p class="suggestion">
                    <SymbolIcon
                        name={PageFailureModel.suggestionSymbol}
                        size={DesignGlyph.toolbar.size}
                        class="suggestion-mark"
                    />
                    <span>{suggestion}</span>
                </p>
            {/each}
        </section>
        <div class="actions">
            <button
                type="button"
                class="action"
                aria-expanded={model.showsDetails}
                data-testid="navigation-failure-details"
                onclick={() => model.toggleDetails()}
            >
                <SymbolIcon name={model.detailsButtonSymbol} size={DesignGlyph.menu.size} strokeWidth={2} />
                {model.detailsButtonTitle}
            </button>
            {#if model.canGoBack}
                <button
                    type="button"
                    class="action"
                    {...{ "aria-description": model.backHint }}
                    data-testid="navigation-failure-back"
                    onclick={() => model.goBack()}
                    {@attach CommandTooltip.of(() => ({ command: BrowserCommand.back, showsKeys: keysActHere }))}
                >
                    <SymbolIcon name="chevron.backward" size={DesignGlyph.menu.size} strokeWidth={2} />
                    {model.backTitle}
                </button>
            {/if}
            <span class="spacer"></span>
            <button
                type="button"
                class="action primary"
                {...{ "aria-description": model.retryHint }}
                data-testid="navigation-failure-retry"
                onclick={() => model.retry()}
                {@attach CommandTooltip.of(() => ({ command: BrowserCommand.reloadPage, showsKeys: keysActHere }))}
            >
                <SymbolIcon name="arrow.clockwise" size={DesignGlyph.menu.size} strokeWidth={2} />
                {model.retryTitle}
            </button>
        </div>
        {#if model.showsDetails}
            <section
                class="card details"
                data-testid="navigation-failure-technical-details"
                transition:Presence.transition={model.detailsMotion}
            >
                <h2 class="card-title">{model.detailsTitle}</h2>
                <dl>
                    {#each model.detailRows as row (row.label)}
                        <div class="detail-row">
                            <dt>{row.label}</dt>
                            <dd>{row.value}</dd>
                        </div>
                    {/each}
                </dl>
            </section>
        {/if}
    </div>
</div>

<style>
    .page-failure {
        --failure-card: var(--crest-surface);
        position: absolute;
        inset: 0;
        overflow: auto;
        background: var(--crest-canvas);
        color: var(--crest-text-display);
        font-family: var(--crest-font-system);
        -webkit-app-region: no-drag;
    }

    .content {
        display: flex;
        flex-direction: column;
        gap: var(--crest-layout-failure-gap);
        max-width: calc(var(--crest-layout-failure-width) + var(--crest-layout-failure-inset) * 2);
        padding: var(--crest-layout-failure-plate) var(--crest-layout-failure-inset);
        margin-inline: auto;
    }

    .status-icon {
        display: grid;
        place-items: center;
        width: var(--crest-layout-failure-plate);
        height: var(--crest-layout-failure-plate);
        border-radius: var(--crest-space-extraLarge);
        background: color-mix(
            in srgb,
            var(--crest-accent) calc(var(--crest-opacity-failure-plate) * 100%),
            transparent
        );
        color: var(--crest-accent);
    }

    .headline {
        display: flex;
        flex-direction: column;
        gap: var(--crest-space-medium);
    }

    .title {
        margin: 0;
        font: var(--crest-type-display-failure);
    }

    .message {
        margin: 0;
        font: var(--crest-type-body);
        color: var(--crest-text-secondary);
    }

    .code {
        margin: 0;
        font: var(--crest-type-note);
        font-family: var(--crest-font-mono);
        color: var(--crest-text-secondary);
        user-select: text;
    }

    .card {
        display: flex;
        flex-direction: column;
        gap: var(--crest-space-medium);
        padding: var(--crest-layout-failure-card-inset);
        border-radius: var(--crest-radius-card);
        background: var(--failure-card);
    }

    .card-title {
        margin: 0;
        font: var(--crest-type-label);
    }

    .suggestion {
        display: flex;
        align-items: flex-start;
        gap: var(--crest-space-small);
        margin: 0;
        font: var(--crest-type-body);
    }

    .suggestion :global(.suggestion-mark) {
        flex: none;
        margin-top: var(--crest-layout-hairline);
        color: var(--crest-accent);
    }

    .actions {
        display: flex;
        flex-wrap: wrap;
        align-items: center;
        gap: var(--crest-space-medium);
    }

    .spacer {
        flex: 1 1 auto;
        min-width: var(--crest-space-extraExtraLarge);
    }

    .action {
        display: inline-flex;
        align-items: center;
        gap: var(--crest-space-small);
        min-height: var(--crest-space-section);
        padding: var(--crest-space-extraSmall) var(--crest-space-large);
        border-radius: var(--crest-radius-control);
        background: var(--failure-card);
        color: var(--crest-text-display);
        font: var(--crest-type-control-title);
    }

    .action:hover {
        background: color-mix(in srgb, var(--failure-card), currentColor calc(var(--crest-opacity-hover) * 100%));
    }

    .action:active {
        background: color-mix(in srgb, var(--failure-card), currentColor calc(var(--crest-opacity-selection) * 100%));
    }

    .action.primary {
        --failure-card: var(--crest-action);
        color: var(--crest-paper);
    }

    .action:focus-visible {
        outline: var(--crest-layout-focus-ring) solid var(--crest-accent);
        outline-offset: var(--crest-layout-hairline);
    }

    dl {
        display: flex;
        flex-direction: column;
        gap: var(--crest-space-small);
        margin: 0;
        user-select: text;
    }

    .detail-row {
        display: flex;
        justify-content: space-between;
        gap: var(--crest-space-medium);
    }

    dt {
        font: var(--crest-type-note);
        color: var(--crest-text-secondary);
    }

    dd {
        margin: 0;
        font: var(--crest-type-note);
        font-family: var(--crest-font-mono);
        text-align: end;
        overflow-wrap: anywhere;
    }

    @media (forced-colors: active) {
        .card,
        .action {
            border: var(--crest-layout-hairline) solid ButtonText;
        }

        .action:focus-visible {
            outline-color: Highlight;
        }
    }
</style>

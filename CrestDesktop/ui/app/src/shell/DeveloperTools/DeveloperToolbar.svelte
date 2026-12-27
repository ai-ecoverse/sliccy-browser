<script lang="ts">
    import { BrowserCommand, SiteControlAction } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../../SymbolIcon.svelte";
    import ChromeButton from "../ChromeButton.svelte";
    import Popover from "../pickers/Popover.svelte";
    import { DeveloperPageModel } from "./DeveloperPageModel.svelte";
    import DeveloperSiteSettings from "./DeveloperSiteSettings.svelte";

    let {
        model,
        keysActHere,
    }: {
        model: DeveloperPageModel;
        /** Whether the window's keys act on the page the bar is for. */
        keysActHere: boolean;
    } = $props();
</script>

<div class="developer-toolbar" role="group" aria-label={DeveloperPageModel.label}>
    <div class="developer-controls">
        <ChromeButton
            className="developer-direct"
            symbol="macbook.and.iphone"
            label={DeveloperPageModel.viewportLabel}
            pressed={!!model.state.viewport}
            hasPopup="menu"
            onClick={(button) => model.openViewport(button)}
        />
        <span class="developer-divider developer-direct" aria-hidden="true"></span>
        <ChromeButton
            className="developer-direct"
            symbol="info.circle.fill"
            label={DeveloperPageModel.siteSettingsLabel}
            pressed={!!model.siteAnchor}
            hasPopup="dialog"
            onClick={(button) => model.openSiteSettings(button)}
        />
        <form class="developer-address" onsubmit={(event) => model.navigate(event)}>
            <input
                aria-label={DeveloperPageModel.addressLabel}
                placeholder={DeveloperPageModel.addressPlaceholder}
                bind:value={model.url}
                autocomplete="off"
                spellcheck={false}
            />
        </form>
        <div class="developer-actions">
            <ChromeButton
                symbol={SiteControlAction.copyLink.symbol}
                label={BrowserCommand.copyPageLink.title}
                command={BrowserCommand.copyPageLink}
                {keysActHere}
                onClick={() => model.copyLink()}
            />
            <span class="developer-divider" aria-hidden="true"></span>
            {#if model.captureControl}
                <ChromeButton
                    symbol={model.captureControl.symbol}
                    label={model.captureControl.title}
                    hasPopup="menu"
                    disabled={!model.canCaptureFullPage}
                    onClick={(button) => model.openCapture(button)}
                />
            {/if}
            {#if model.offersImageClipboard}
                <ChromeButton
                    symbol={SiteControlAction.capturePage.symbol}
                    label={SiteControlAction.capturePage.shortTitle}
                    command={BrowserCommand.capturePage}
                    {keysActHere}
                    pressed={model.commandSelection}
                    disabled={!model.canCaptureRegion}
                    onClick={() => model.beginCapture()}
                />
            {/if}
            <span class="developer-divider" aria-hidden="true"></span>
            {#each model.inspectorControls as control (control.action.name)}
                <ChromeButton
                    symbol={control.action.symbol}
                    label={control.action.title}
                    pressed={model.isInspecting(control)}
                    disabled={!model.canInspect}
                    onClick={() => model.inspect(control.action)}
                />
            {/each}
        </div>
        <div class="developer-overflow">
            <ChromeButton
                symbol="ellipsis"
                label={DeveloperPageModel.toolsLabel}
                hasPopup="menu"
                onClick={(button) => model.openTools(button)}
            />
        </div>
    </div>
</div>

{#if model.siteAnchor}
    <DeveloperSiteSettings tools={model} anchor={model.siteAnchor} />
{/if}
{#if model.editingViewport && model.viewportAnchor}
    <Popover
        anchor={model.viewportAnchor.getBoundingClientRect()}
        ignore={model.viewportAnchor}
        label={DeveloperPageModel.viewportLabel}
        edge="bottom"
        onClose={() => model.closeViewportEditor()}
    >
        <form class="viewport-fields" onsubmit={(event) => model.applyCustomViewport(event)}>
            <input aria-label={DeveloperPageModel.viewportWidthLabel} bind:value={model.width} inputmode="numeric" />
            <span aria-hidden="true">×</span>
            <input aria-label={DeveloperPageModel.viewportHeightLabel} bind:value={model.height} inputmode="numeric" />
            <button
                type="submit"
                class="chrome-button"
                aria-label={DeveloperPageModel.applyViewportLabel}
                disabled={!model.validCustomSize}
            >
                <SymbolIcon name="checkmark" role={glyphs.compactControl} />
            </button>
        </form>
    </Popover>
{/if}

<style>
    .developer-toolbar {
        position: relative;
        z-index: 2;
        flex: none;
        container-type: inline-size;
        color: var(--crest-display-ink);
        background: repeating-linear-gradient(
                -45deg,
                transparent 0 14px,
                color-mix(in srgb, var(--crest-display-ink) 4.5%, transparent) 14px 22px
            )
            var(--crest-flyout);
        border-bottom: 1px solid var(--crest-divider);
    }

    .developer-controls,
    .developer-actions,
    .viewport-fields {
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
    }

    .developer-controls {
        padding: var(--crest-space-small) var(--crest-space-medium);
    }

    .developer-controls :global(button),
    .developer-controls input {
        -webkit-app-region: no-drag;
    }

    .developer-controls :global(button[aria-pressed="true"]) {
        color: var(--chrome-accent);
    }

    .developer-divider {
        align-self: stretch;
        width: 1px;
        margin-block: var(--crest-space-small);
        background: var(--crest-divider);
    }

    .developer-address {
        flex: 1;
        min-width: 0;
    }

    .developer-address input,
    .viewport-fields input {
        box-sizing: border-box;
        width: 100%;
        min-width: 0;
        appearance: none;
        font: var(--crest-type-metadata);
        font-family: var(--crest-font-mono);
        color: inherit;
        background: transparent;
        border: 1px solid transparent;
        border-radius: var(--crest-radius-control);
        padding: var(--crest-space-small);
    }

    .developer-address input:focus,
    .viewport-fields input {
        border-color: var(--crest-divider);
    }

    .developer-overflow {
        display: none;
    }

    @container (max-width: 420px) {
        .developer-overflow {
            display: block;
        }
        .developer-actions {
            display: none;
        }
    }

    .viewport-fields {
        padding: var(--crest-space-medium);
    }

    .viewport-fields input {
        width: 7ch;
    }
</style>

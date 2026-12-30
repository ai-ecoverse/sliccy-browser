<script lang="ts">
    import { untrack } from "svelte";

    import { DesignLayout, DesignSpacing, SidebarChromeLabel } from "@crest/contracts";
    import type { ShellSidePanel } from "@crest/core-client";
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../../SymbolIcon.svelte";
    import ChromeButton from "../ChromeButton.svelte";
    import { SplitColumnLayout } from "../SplitColumnLayout";
    import { ExtensionSidePanelArtwork } from "./ExtensionSidePanelArtwork.svelte";
    import { SidePanelWidth } from "./SidePanelWidth.svelte";
    import type { WindowExtensionPanels } from "./WindowExtensionPanels.svelte";

    /** A trailing card in the page row, as in BrowserExtensionSidePanelCard. */
    let {
        panels,
        panel,
        width,
        maximumWidth,
    }: { panels: WindowExtensionPanels; panel: ShellSidePanel; width: number; maximumWidth: number } = $props();
    const artwork = untrack(() => new ExtensionSidePanelArtwork(panels, panel));
</script>

<div class="split-divider">
    <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
    <div
        class={["split-divider-handle", panels.width.active && "active"]}
        style:width="{SplitColumnLayout.handleHitWidth}px"
        style:left="{(SplitColumnLayout.gap - SplitColumnLayout.handleHitWidth) / 2}px"
        role="separator"
        aria-orientation="vertical"
        aria-label={SidebarChromeLabel.resizeSidePanel.text}
        aria-valuemin={Math.min(SidePanelWidth.minimum, maximumWidth)}
        aria-valuemax={maximumWidth}
        aria-valuenow={width}
        tabindex={0}
        onpointerdown={(event) => panels.width.begin(event, width)}
        onpointermove={(event) => panels.width.move(event)}
        onpointerup={(event) => panels.width.finish(event)}
        onpointercancel={(event) => panels.width.cancel(event)}
        onlostpointercapture={(event) => panels.width.cancel(event)}
        onkeydown={(event) => panels.width.step(event, width)}
        {@attach (handle) => panels.width.attached(handle)}
    >
        <span class="split-divider-indicator" aria-hidden="true"></span>
    </div>
</div>
<div
    class="extension-side-panel"
    role="group"
    aria-label={panels.label}
    style:width="{width}px"
    style:--panel-header-height="{DesignLayout.sidePanelHeader.points}px"
    style:--panel-header-inset="{DesignSpacing.small.points}px"
    style:--panel-close-size="{DesignLayout.sidebarWidgetControl.points}px"
>
    <div class="extension-side-panel-header">
        {#if artwork.url}
            <img src={artwork.url} alt="" width={glyphs.toolbar.size} height={glyphs.toolbar.size} draggable="false" />
        {:else}
            <SymbolIcon name="puzzlepiece.extension.fill" role={glyphs.toolbar} />
        {/if}
        <span>{panel.title}</span>
        <ChromeButton
            symbol="xmark"
            label={SidebarChromeLabel.closeSidePanel.text}
            className="extension-side-panel-close"
            onClick={() => panels.close(panel)}
        />
    </div>
    <embed type="application/x-chromium-surface-embed" data-content-id={panel.contentId} title={panel.title} />
</div>

<style>
    /* A held divider keeps pointer hit testing in the shell over both embedded documents. */
    .split-divider-handle.active::before {
        content: "";
        position: fixed;
        inset: 0;
    }

    /* The panel stands on Crest's paper, so its button takes the paper's ink, not the Space's. */
    .extension-side-panel {
        --fg: var(--crest-display-ink);
        --fg-secondary: var(--crest-secondary-ink);
        position: relative;
        display: grid;
        /* A long name shortens in the header instead of widening the column past the panel's edge. */
        grid-template-columns: minmax(0, 1fr);
        grid-template-rows: auto minmax(0, 1fr);
        min-height: 0;
        flex: none;
        overflow: hidden;
        isolation: isolate;
        border-radius: var(--page-inner-corner, var(--page-corner));
        -webkit-app-region: no-drag;
    }

    /* The ground behind the panel's page stands a pixel in, as a page card's does. */
    .extension-side-panel::before {
        content: "";
        position: absolute;
        inset: 1px;
        z-index: -1;
        border-radius: max(0px, calc(var(--page-inner-corner, var(--page-corner)) - 1px));
        background: var(--crest-surface);
    }

    .extension-side-panel-header {
        display: flex;
        gap: var(--panel-header-inset);
        height: var(--panel-header-height);
        align-items: center;
        padding-inline: var(--panel-header-inset);
        background: var(--crest-surface);
        border-bottom: var(--crest-hairline) solid var(--crest-divider);
        font: var(--crest-type-body);
        white-space: nowrap;
    }

    .extension-side-panel-header span {
        flex: 1;
        min-width: 0;
        overflow: hidden;
        text-overflow: ellipsis;
    }

    .extension-side-panel-header :global(.extension-side-panel-close) {
        width: var(--panel-close-size);
        height: var(--panel-close-size);
    }

    embed {
        display: block;
        width: 100%;
        height: 100%;
        border: 0;
    }
</style>

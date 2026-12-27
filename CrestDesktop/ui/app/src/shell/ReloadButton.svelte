<script lang="ts">
    import { untrack } from "svelte";

    import { glyphs } from "@crest/design";

    import { GlyphReplacement } from "../palette/CommandPalette/GlyphReplacement";
    import SymbolIcon from "../SymbolIcon.svelte";
    import ChromeButton from "./ChromeButton.svelte";
    import type { NavigationButtonsModel } from "./NavigationButtonsModel.svelte";
    import { PageReloadModel } from "./Sidebar/PageReloadModel.svelte";

    /** Reload, or Stop while the page loads. */
    let {
        model,
        keysActHere = true,
    }: {
        model: NavigationButtonsModel;
        /** Whether the window's keys act on the page the button reloads. */
        keysActHere?: boolean;
    } = $props();

    const reload = new PageReloadModel(untrack(() => model));
</script>

<ChromeButton
    label={model.reloadLabel}
    command={model.reloadCommand}
    {keysActHere}
    disabled={!model.hasPage}
    className="navigation-button"
    onClick={() => reload.activate()}
>
    <span class="reload-glyph" bind:this={reload.icon} aria-hidden="true">
        {#key reload.symbol}
            <span transition:GlyphReplacement.control>
                <SymbolIcon name={reload.symbol} size={glyphs.toolbar.size} />
            </span>
        {/key}
    </span>
</ChromeButton>

<style>
    .reload-glyph {
        display: grid;
        place-items: center;
    }

    .reload-glyph > span {
        grid-area: 1 / 1;
        display: grid;
    }
</style>

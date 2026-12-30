<script lang="ts">
    import { SettingsLabel, TextFormat } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import KeyCaps from "../../keys/KeyCaps.svelte";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { ShortcutSettingsRow } from "./ShortcutSettingsRow";
    import type { ShortcutsModel } from "./ShortcutsModel.svelte";

    /**
     * The default keys of a row that has others, and the arrow that puts them
     * back, which keep their room while the row has nothing to put back.
     */
    let { row, model }: { row: ShortcutSettingsRow; model: ShortcutsModel } = $props();

    const resetLabel = $derived(TextFormat.shared.format(SettingsLabel.resetNamedToDefault.text, [row.title]));
</script>

<span class={["was", row.showsDefault && "shown"]} aria-hidden={!row.showsDefault}>
    {SettingsLabel.previousKeys.text}
    {#if row.defaultCaps.length > 0}<KeyCaps caps={row.defaultCaps} compact />{:else}{SettingsLabel.noKeys.text}{/if}
</span>
<button
    type="button"
    class={["settings-row-reset", row.isCustomized && "shown"]}
    aria-label={resetLabel}
    inert={!row.isCustomized}
    onclick={() => model.reset(row)}
    {@attach ChromeButtonPress.surface}
    {@attach CommandTooltip.of(() => ({ title: resetLabel }))}
>
    <SymbolIcon name="arrow.counterclockwise" size={11} />
</button>

<style>
    .was {
        display: flex;
        flex: none;
        align-items: center;
        gap: var(--crest-space-extraSmall);
        font: var(--crest-type-metadata);
        color: var(--settings-secondary);
    }

    .was,
    .settings-row-reset {
        flex: none;
        opacity: 0;
        transition: opacity var(--crest-row-surface-duration) var(--crest-row-surface-easing);
    }

    .was.shown,
    .settings-row-reset.shown {
        opacity: 1;
    }

    @media (prefers-reduced-motion: reduce) {
        .was,
        .settings-row-reset {
            transition: none;
        }
    }
</style>

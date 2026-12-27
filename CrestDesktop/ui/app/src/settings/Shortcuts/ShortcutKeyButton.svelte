<script lang="ts">
    import { SettingsLabel, TextFormat } from "@crest/contracts";

    import { ShortcutKeys } from "../../core/ShortcutKeys";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import KeyCaps from "../../keys/KeyCaps.svelte";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { ShortcutSettingsRow } from "./ShortcutSettingsRow";
    import type { ShortcutsModel } from "./ShortcutsModel.svelte";

    /** The one button that is a row's keys: pressing it waits for new ones in its place. */
    let { row, model }: { row: ShortcutSettingsRow; model: ShortcutsModel } = $props();

    const recording = $derived(model.recording?.rowId === row.id ? model.recording : null);
    const prompt = $derived(recording ? model.promptOf(row, recording) : null);
    const label = $derived(TextFormat.shared.format(SettingsLabel.shortcutForCommand.text, [row.title]));
    const unspelled = $derived((row.differs ? SettingsLabel.numbersDiffer : SettingsLabel.noShortcut).text);
    const value = $derived(prompt ?? (ShortcutKeys.spokenText(row.caps) || unspelled));
</script>

<button
    type="button"
    class={["keys", recording && "recording", !row.hasKeys && "empty"]}
    aria-label={`${label}, ${value}`}
    onclick={() => model.toggleRecording(row)}
    {@attach ChromeButtonPress.surface}
    {@attach recording && ((button) => model.rowKeys.wait(button))}
    {@attach CommandTooltip.of(() => ({ title: SettingsLabel.shortcutRecorderHelp.text }))}
>
    {#if prompt}
        <span class="prompt">{prompt}</span>
    {:else if row.caps.length > 0}
        <KeyCaps caps={row.caps} />
    {:else if row.differs}
        {SettingsLabel.numbersDiffer.text}
    {:else}
        <SymbolIcon name="plus" size={12} />{SettingsLabel.addKeys.text}
    {/if}
</button>

<style>
    .keys {
        display: flex;
        flex: none;
        align-items: center;
        justify-content: center;
        gap: var(--crest-space-extraSmall);
        box-sizing: border-box;
        width: var(--shortcut-keys-width);
        height: 28px;
        padding: 0 var(--crest-space-extraSmall);
        overflow: hidden;
        border: 0;
        border-radius: var(--crest-radius-compact);
        background: transparent;
        color: inherit;
        font: inherit;
        white-space: nowrap;
    }

    .keys.empty {
        background: rgb(var(--settings-primary) / var(--crest-opacity-chrome-surface));
        color: var(--settings-secondary);
    }

    .keys:hover {
        background: rgb(var(--settings-primary) / var(--crest-opacity-hover));
    }

    .keys.recording {
        background: var(--crest-action);
        color: white;
    }

    @media (forced-colors: none) {
        /* The fill says the button waits. */
        .keys.recording {
            outline: none !important;
        }
    }

    .prompt {
        overflow: hidden;
        text-overflow: ellipsis;
    }
</style>

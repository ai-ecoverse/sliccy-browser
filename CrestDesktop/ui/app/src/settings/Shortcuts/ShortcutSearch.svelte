<script lang="ts">
    import { SettingsLabel } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import KeyCaps from "../../keys/KeyCaps.svelte";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { FocusReturn } from "./FocusReturn";
    import type { ShortcutsModel } from "./ShortcutsModel.svelte";

    /**
     * Looks for a shortcut by words or by pressing its keys, one field in the
     * other's place, and puts every one back, as the Mac's
     * BrowserShortcutSettingsControls. The buttons leave the keyboard where it
     * is, since a field that waits for keys stops as it goes, and Find by Keys
     * takes it from what goes.
     */
    let { model }: { model: ShortcutsModel } = $props();

    const search = SettingsLabel.searchShortcuts.text;
    const clear = SettingsLabel.clearSearch.text;
    let byKeys = $state<HTMLElement>();
    let words = $state<HTMLElement>();
    const returnsFocus = FocusReturn.to(() => byKeys);
    const returnsToWords = FocusReturn.to(() => words);
</script>

<div class="controls">
    {#if model.findsByKeys}
        <div class={["settings-search-field", !model.keysFound && "waiting"]}>
            <SymbolIcon name="keyboard" size={14} />
            <span class="found">
                {#if model.keysFound}
                    <KeyCaps caps={model.keysFound} />
                {:else}
                    <span
                        class="prompt"
                        role="status"
                        tabindex="-1"
                        {@attach (prompt) => model.searchKeys.wait(prompt)}
                        {@attach returnsFocus}
                    >
                        {SettingsLabel.pressKeysToFind.text}
                    </span>
                {/if}
            </span>
            <button
                type="button"
                class="clear"
                aria-label={clear}
                onmousedown={(event) => event.preventDefault()}
                onclick={() => model.toggleKeySearch()}
                {@attach returnsFocus}
                {@attach CommandTooltip.of(() => ({ title: clear }))}
            >
                <SymbolIcon name="xmark.circle.fill" size={13} />
            </button>
        </div>
    {:else}
        <span class="settings-search-field">
            <SymbolIcon name="magnifyingglass" size={13} />
            <input
                bind:this={words}
                value={model.search}
                placeholder={search}
                aria-label={search}
                oninput={(event) => (model.search = event.currentTarget.value)}
            />
            {#if model.search}
                <button
                    type="button"
                    class="clear"
                    aria-label={clear}
                    onmousedown={(event) => event.preventDefault()}
                    onclick={() => (model.search = "")}
                    {@attach returnsToWords}
                    {@attach CommandTooltip.of(() => ({ title: clear }))}
                >
                    <SymbolIcon name="xmark.circle.fill" size={13} />
                </button>
            {/if}
        </span>
    {/if}
    <button
        bind:this={byKeys}
        type="button"
        class={["settings-button", "by-keys", model.findsByKeys && "chosen"]}
        aria-pressed={model.findsByKeys}
        onmousedown={(event) => event.preventDefault()}
        onclick={() => model.toggleKeySearch()}
        {@attach ChromeButtonPress.surface}
        {@attach CommandTooltip.of(() => ({ title: SettingsLabel.findByKeysHelp.text }))}
    >
        <SymbolIcon name="keyboard" size={14} />{SettingsLabel.findByKeys.text}
    </button>
    <button
        type="button"
        class="settings-button"
        disabled={!model.canResetAll}
        onclick={() => model.requestResetAll()}
        {@attach ChromeButtonPress.surface}
    >
        {SettingsLabel.resetAllEllipsis.text}
    </button>
</div>

<style>
    .controls {
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
    }

    .controls .settings-search-field {
        box-sizing: border-box;
        flex: 1;
        min-width: 0;
    }

    .waiting {
        outline: 2px solid var(--settings-accent);
    }

    .found {
        display: flex;
        flex: 1;
        min-width: 0;
        color: var(--settings-ink);
    }

    .prompt {
        overflow: hidden;
        /* The field's own ring says it waits. */
        outline: none !important;
        text-overflow: ellipsis;
        white-space: nowrap;
        color: var(--settings-secondary);
    }

    .clear {
        display: grid;
        flex: none;
        padding: 0;
        border: 0;
        background: transparent;
        color: inherit;
    }

    .settings-button {
        flex: none;
        min-height: 28px;
        white-space: nowrap;
    }

    .by-keys.chosen,
    .by-keys.chosen:hover {
        background: var(--crest-action);
        color: white;
    }
</style>

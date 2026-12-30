<script lang="ts">
    import { SettingsLabel, TextFormat } from "@crest/contracts";
    import { motion } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import KeyCaps from "../../keys/KeyCaps.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import ShortcutDefaultKeys from "./ShortcutDefaultKeys.svelte";
    import ShortcutKeyButton from "./ShortcutKeyButton.svelte";
    import ShortcutQuestionView from "./ShortcutQuestionView.svelte";
    import type { ShortcutSettingsRow } from "./ShortcutSettingsRow";
    import type { ShortcutsModel } from "./ShortcutsModel.svelte";

    /**
     * A shortcut's row, as the Mac's BrowserShortcutRowView: what it does, the
     * keys it had, the button that holds and takes its keys, and its menu; a
     * row of the system's keys has a lock in their place. Everything keeps its
     * place whatever the row shows, and a question is asked over the row.
     */
    let { row, model }: { row: ShortcutSettingsRow; model: ShortcutsModel } = $props();

    const question = $derived(model.question?.rowId === row.id ? model.question : null);
    const actionsLabel = $derived(TextFormat.shared.format(SettingsLabel.shortcutActionsForCommand.text, [row.title]));
    const fade = { pose: { opacity: 0 }, timing: motion.surface };
</script>

<!-- The row's menu repeats what its button offers; the row itself is not a control. -->
<!-- svelte-ignore a11y_no_static_element_interactions -->
<div class="row" oncontextmenu={(event) => model.openMenuAt(row, event)}>
    <span class="symbol"><SymbolIcon name={row.symbol} size={15} /></span>
    <div class="place">
        <div class={["content", question && "asking"]} inert={question !== null}>
            <span class="text">
                <span class="title" title={row.title}>{row.title}</span>
                {#if row.detail || row.alternates.length > 0}
                    <span class="detail">
                        {#if row.detail}<span class="reason">{row.detail}</span>{/if}
                        {#if row.alternates.length > 0}
                            <span>{SettingsLabel.otherKeys.text}</span>
                            {#each row.alternates as caps, index (index)}
                                <KeyCaps {caps} compact />
                            {/each}
                        {/if}
                    </span>
                {/if}
            </span>
            {#if row.subject}
                <ShortcutDefaultKeys {row} {model} />
                <ShortcutKeyButton {row} {model} />
                <button
                    type="button"
                    class="settings-icon-button"
                    aria-haspopup="menu"
                    aria-label={actionsLabel}
                    onclick={(event) => model.openMenuBelow(row, event.currentTarget)}
                    {@attach CommandTooltip.of(() => ({ title: SettingsLabel.shortcutActions.text }))}
                >
                    <SymbolIcon name="ellipsis" size={14} />
                </button>
            {:else}
                <span class="kept">
                    {#if row.caps.length > 0}<KeyCaps caps={row.caps} />{:else}{SettingsLabel.noKeys.text}{/if}
                </span>
                <span
                    class="lock"
                    role="img"
                    aria-label={SettingsLabel.systemKeepsKeys.text}
                    {@attach CommandTooltip.of(() => ({ title: SettingsLabel.systemKeepsKeys.text }))}
                >
                    <SymbolIcon name="lock.fill" size={12} />
                </span>
            {/if}
        </div>
        {#if question}
            <div class="question" in:Presence.transition={fade} out:Presence.transition={fade}>
                <ShortcutQuestionView title={row.title} {question} {model} />
            </div>
        {/if}
    </div>
</div>

<style>
    .row {
        --shortcut-symbol-width: 20px;
        position: relative;
        display: flex;
        align-items: center;
        gap: var(--crest-space-medium);
        box-sizing: border-box;
        height: 44px;
        padding-inline: var(--crest-space-medium);
    }

    .row + :global(.row)::before {
        content: "";
        position: absolute;
        inset: 0 0 auto calc(2 * var(--crest-space-medium) + var(--shortcut-symbol-width));
        height: var(--crest-layout-hairline);
        background: var(--settings-hairline);
    }

    .symbol {
        display: grid;
        flex: none;
        place-items: center;
        width: var(--shortcut-symbol-width);
        color: var(--settings-secondary);
    }

    .place {
        display: grid;
        flex: 1;
        min-width: 0;
    }

    .content,
    .question {
        grid-area: 1 / 1;
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
        min-width: 0;
    }

    .content {
        transition: opacity var(--crest-row-surface-duration) var(--crest-row-surface-easing);
    }

    .content.asking {
        opacity: 0;
    }

    .text {
        display: grid;
        flex: 1;
        min-width: 0;
    }

    .title,
    .reason {
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
    }

    .detail {
        display: flex;
        align-items: center;
        gap: var(--crest-space-extraSmall);
        min-width: 0;
        height: var(--crest-layout-compact-key-cap-size);
        font: var(--crest-type-metadata);
        color: var(--settings-secondary);
    }

    .kept {
        display: flex;
        flex: none;
        justify-content: center;
        width: var(--shortcut-keys-width);
        color: var(--settings-secondary);
    }

    .lock {
        display: grid;
        flex: none;
        place-items: center;
        width: 26px;
        color: var(--settings-secondary);
    }

    @media (prefers-reduced-motion: reduce) {
        .content {
            transition: none;
        }
    }
</style>

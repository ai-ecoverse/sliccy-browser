<script lang="ts">
    import { untrack } from "svelte";

    import { SettingsLabel, type SettingsRow, ShortcutFilter } from "@crest/contracts";

    import type { Session } from "../../Session";
    import type { CoreMenuPresenter } from "../../shell/ContextMenu/CoreMenuPresenter";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import Segmented from "../controls/Segmented.svelte";
    import type { SettingsCommits } from "../SettingsCommits";
    import ShortcutRow from "./ShortcutRow.svelte";
    import ShortcutSearch from "./ShortcutSearch.svelte";
    import { ShortcutsModel } from "./ShortcutsModel.svelte";

    /** The shortcut settings (`SettingsSurface.shortcuts`), as the Mac's BrowserShortcutSettingsView. */
    let {
        session,
        menus,
        commits,
    }: { row: SettingsRow; session: Session; menus: CoreMenuPresenter; commits: SettingsCommits } = $props();

    const model = new ShortcutsModel(
        untrack(() => session),
        untrack(() => menus),
        untrack(() => commits),
    );
    const filters = ShortcutFilter.all.map((filter) => ({ label: filter.title, value: filter }));
    const guidance = $derived(model.recording ? SettingsLabel.shortcutWaitGuidance : SettingsLabel.shortcutGuidance);
    /** The system's own keys can't be changed by pressing them. */
    const takesKeys = $derived(model.filter !== ShortcutFilter.setBySystem);
</script>

<div class="shortcuts">
    <ShortcutSearch {model} />
    <Segmented
        value={model.filter}
        choices={filters}
        label={SettingsLabel.showShortcuts.text}
        onChange={(filter) => (model.filter = filter)}
    />
    {#each model.groups as group (group.id)}
        <section class="settings-group">
            <div class="settings-group-header"><h3>{group.title}</h3></div>
            <div class="settings-card">
                {#each group.rows as row (row.id)}
                    <ShortcutRow {row} {model} />
                {/each}
            </div>
        </section>
    {:else}
        <p class="empty"><SymbolIcon name="keyboard" size={28} />{model.emptyTitle}</p>
    {/each}
    {#if takesKeys}<p class="settings-footer">{guidance.text}</p>{/if}
    <div class="visually-hidden" role="status" aria-live="polite">{model.announcement}</div>
</div>

<style>
    .shortcuts {
        /* One column for every row's keys, wide enough for Ctrl, Alt, Shift and a named key as Windows spells them. */
        --shortcut-keys-width: 184px;

        position: relative;
        display: grid;
        gap: var(--crest-space-medium);
    }

    .shortcuts > :global(.settings-segmented) {
        display: flex;
        /* The first group stands as far below as the groups do from each other. */
        margin-bottom: var(--crest-space-small);
    }

    .shortcuts > :global(.settings-segmented button) {
        flex: 1;
    }

    .settings-group {
        margin-bottom: var(--crest-space-small);
    }

    .settings-footer {
        margin-top: 0;
    }

    .empty {
        display: grid;
        justify-items: center;
        gap: var(--crest-space-small);
        margin: var(--crest-space-extraLarge) 0;
        text-align: center;
        overflow-wrap: anywhere;
        color: var(--settings-secondary);
    }
</style>

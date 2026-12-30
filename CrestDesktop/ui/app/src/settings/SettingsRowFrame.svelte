<script lang="ts">
    import { type Snippet, untrack } from "svelte";

    import type { SettingsRow } from "@crest/contracts";

    import { CommandTooltip } from "../keys/CommandTooltip.svelte";
    import SymbolIcon from "../SymbolIcon.svelte";
    import { Row } from "./controls";
    import type { SettingsPageModel } from "./SettingsPageModel.svelte";
    import { SettingsRowFrameModel } from "./SettingsRowFrameModel";

    /**
     * A row of a page the core describes around its control, as the Mac's
     * `CrestSettingRow`: its title and the line under it, the reset in a slot
     * beside the title that keeps its place whether or not it shows, the
     * core's note before the control, and the row's menu with its reset.
     */
    let {
        row,
        page,
        htmlFor,
        children,
    }: {
        row: SettingsRow;
        page: SettingsPageModel;
        /** The control the title labels. */
        htmlFor?: string;
        children: Snippet;
    } = $props();

    const frame = new SettingsRowFrameModel(untrack(() => page));
</script>

{#snippet reset()}
    <button
        type="button"
        class={["settings-row-reset", "settings-row-reset-slot", frame.showsReset(row) && "shown"]}
        style:transition={frame.fade}
        aria-label={frame.resetName(row)}
        inert={!frame.showsReset(row)}
        disabled={!row.isEnabled}
        onclick={() => frame.reset(row)}
        {@attach CommandTooltip.of(() => ({ title: frame.resetName(row) }))}
    >
        <SymbolIcon name="arrow.counterclockwise" size={10} strokeWidth={2.75} />
    </button>
{/snippet}

<Row
    title={row.title}
    subtitle={row.subtitle ?? undefined}
    {htmlFor}
    testId={row.item.accessibilityIdentifier}
    accessory={reset}
    onContextMenu={(event) => frame.openMenu(row, event)}
>
    {#if row.note}
        <span
            class="settings-row-note"
            class:shown={row.note.applies}
            style:transition={frame.fade}
            aria-hidden={!row.note.applies}
        >
            {row.note.text}
        </span>
    {/if}
    {@render children()}
</Row>

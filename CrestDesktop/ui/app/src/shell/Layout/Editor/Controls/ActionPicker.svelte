<script lang="ts">
    import type { BrowserCommand, LayoutActionSection } from "@crest/contracts";

    import { Button } from "../../../../settings/controls";
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import { Popover } from "../../../pickers";
    import type { LayoutEditorSession } from "../LayoutEditorSession.svelte";
    import { ActionFlyout } from "./ActionFlyout.svelte";

    /** A button that offers the actions of `sections` in a flyout, and hands on the one chosen. */
    let {
        editor,
        title,
        sections,
        onChoose,
    }: {
        editor: LayoutEditorSession;
        title: string;
        sections: readonly LayoutActionSection[];
        onChoose: (command: BrowserCommand) => void;
    } = $props();

    let holder = $state<HTMLElement | null>(null);
    const flyout = new ActionFlyout((command) => onChoose(command));
</script>

<span bind:this={holder} class="layout-action-picker">
    <Button disabled={sections.length === 0} onClick={() => flyout.toggle()}>
        <SymbolIcon name="plus" size={13} />
        {title}
    </Button>
</span>
{#if flyout.isOpen && holder}
    <Popover
        anchor={holder.getBoundingClientRect()}
        label={title}
        edge="bottom"
        className="layout-action-flyout"
        onClose={() => flyout.close()}
    >
        <div class="layout-action-list">
            {#each sections as { section, actions } (section.name)}
                <h4>{section.title}</h4>
                {#each actions as { command } (command.name)}
                    <button type="button" onclick={() => flyout.choose(command)}>
                        <SymbolIcon name={editor.contents.symbol(command)} size={15} />
                        {command.title}
                    </button>
                {/each}
            {/each}
        </div>
    </Popover>
{/if}

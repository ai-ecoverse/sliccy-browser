<script lang="ts">
    import type { Snippet } from "svelte";
    import type { Attachment } from "svelte/attachments";

    import type { DownloadRowPresentation } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { DownloadRowMenus } from "./DownloadRowMenus";
    import { DownloadRowModel } from "./DownloadRowModel.svelte";
    import DownloadRowText from "./DownloadRowText.svelte";
    import { DownloadRowWidth } from "./DownloadRowWidth.svelte";
    import ProgressRing from "./ProgressRing.svelte";

    /**
     * One download as the sidebar's Downloads list shows it, matching the Mac's
     * BrowserUtilityDownloadRow: renders the core's DownloadRowPresentation.
     * A finished file shows the picture its list gives it, where it gives one.
     */
    let {
        presentation,
        menus,
        picture,
        pickUp,
    }: {
        presentation: DownloadRowPresentation;
        menus: DownloadRowMenus;
        /** The finished file's picture, in place of its kind's symbol. */
        picture?: Snippet;
        /** What lays the row open to the hand, which picks the file up by its picture. */
        pickUp?: Attachment<HTMLElement>;
    } = $props();

    const width = new DownloadRowWidth();
    const model = $derived(new DownloadRowModel(presentation, menus, width));
</script>

{#snippet rowButton(
    symbol: string,
    title: string,
    onClick: (event: MouseEvent & { currentTarget: HTMLButtonElement }) => void,
    destructive: boolean,
)}
    <button
        class={["chrome-button download-action", destructive && "destructive"]}
        aria-label={title}
        onclick={onClick}
        {@attach CommandTooltip.of(() => ({ title }))}
    >
        <SymbolIcon name={symbol} size={14} />
    </button>
{/snippet}

{#snippet downloadIcon()}
    {#if picture && model.download.phase.isComplete}
        {@render picture()}
    {:else if model.presentation.phaseSymbol}
        <span class="download-icon" style:color={model.phaseToneColor}>
            <SymbolIcon name={model.presentation.phaseSymbol} size={18} />
        </span>
    {:else if model.showsProgressRing}
        <span class="download-icon">
            <ProgressRing value={model.progress} size={26} />
            <SymbolIcon name={model.presentation.fileKind.symbol} size={11} class="download-ring-kind" />
        </span>
    {:else if model.showsFileIcon}
        <span class="download-icon">
            <SymbolIcon name={model.presentation.fileKind.symbol} size={18} />
        </span>
    {/if}
{/snippet}

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div
    class={["download-row", model.needsAttention && "attention"]}
    {@attach (element) => width.observe(element)}
    oncontextmenu={(event) => model.openContextMenu(event)}
>
    <button
        class="download-label"
        disabled={!model.canOpenPrimary}
        aria-label={model.presentation.accessibilityLabel}
        {...{ "aria-description": model.presentation.accessibilitySummary }}
        onclick={() => model.openPrimary()}
        {@attach pickUp}
    >
        {@render downloadIcon()}
        <DownloadRowText {model} />
    </button>
    {#if model.presentation.secondaryAction}
        {@render rowButton(
            model.presentation.secondaryAction.symbol,
            model.presentation.secondaryAction.title,
            () => model.runSecondaryAction(),
            model.presentation.secondaryAction.isDestructive,
        )}
    {/if}
    {#if model.presentation.directFinishedDestination}
        {@render rowButton(
            model.presentation.directFinishedDestination.symbol,
            model.presentation.directFinishedDestination.title,
            () => model.openDirectDestination(),
            false,
        )}
    {:else if model.showsFinishedMenuButton}
        {@render rowButton(
            model.presentation.primaryAction.symbol,
            model.presentation.primaryAction.title,
            (event) => model.openFinishedMenu(event),
            false,
        )}
    {/if}
    {#if model.showsPrimaryActionButton}
        {@render rowButton(
            model.presentation.primaryAction.symbol,
            model.presentation.primaryAction.title,
            () => model.runPrimaryAction(),
            model.presentation.primaryAction.isDestructive,
        )}
    {/if}
</div>

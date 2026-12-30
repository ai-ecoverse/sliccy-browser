<script lang="ts">
    import type { DownloadUtilityRow } from "@crest/contracts";
    import { UtilitySurface } from "@crest/contracts";

    import type { Downloads } from "../../Downloads.svelte";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import type { DownloadRowMenus } from "../../shell/DownloadsPanel/DownloadRowMenus";
    import { DownloadRowModel } from "../../shell/DownloadsPanel/DownloadRowModel.svelte";
    import { DownloadRowWidth } from "../../shell/DownloadsPanel/DownloadRowWidth.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { DownloadPickUp } from "./DownloadPickUp.svelte";
    import DownloadThumbnail from "./DownloadThumbnail.svelte";
    import LibraryBadge from "./LibraryBadge.svelte";
    import LibraryTileLabel from "./LibraryTileLabel.svelte";

    /**
     * A download as a Library tile, as the Mac's BrowserUtilityDownloadTile:
     * the file as it looks once finished, which it opens or picks up by its
     * picture (DownloadPickUp), its progress while
     * it arrives, and at its corner the control that pauses, resumes or
     * retries it. Its menu is the download row's.
     */
    let {
        row,
        session,
        downloads,
        menus,
    }: { row: DownloadUtilityRow; session: Session; downloads: Downloads | null; menus: DownloadRowMenus } = $props();

    /** The download as its latest change shows it, or as the list answered it. */
    const presentation = $derived(session.state.downloadRows.get(row.id) ?? row.presentation);

    const width = new DownloadRowWidth();
    const model = $derived(new DownloadRowModel(presentation, menus, width));
    let lifted = $state<HTMLElement>();
    const pickUp = new DownloadPickUp({
        get downloadId() {
            return DownloadPickUp.finished(presentation.download);
        },
        get downloads() {
            return downloads;
        },
        get picture() {
            return lifted ?? null;
        },
        hand: null,
    });
</script>

{#snippet label()}
    <LibraryTileLabel title={model.download.filename} subtitle={presentation.tileSubtitle}>
        {#snippet picture()}<span class="library-mark">
                <DownloadThumbnail {presentation} {downloads} carried={pickUp.isCarried} bind:element={lifted} />
                <LibraryBadge surface={UtilitySurface.downloads} />
            </span>{/snippet}
    </LibraryTileLabel>
{/snippet}

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div class="library-tile-download" oncontextmenu={(event) => model.openContextMenu(event)}>
    {#if presentation.primaryDestination}
        <button
            type="button"
            class="chrome-button library-tile"
            aria-label={presentation.primaryDestination.title}
            {...{ "aria-description": model.download.filename }}
            onclick={() => model.openPrimary()}
            {@attach ChromeButtonPress.surface}
            {@attach (element) => pickUp.attach(element)}
        >
            {@render label()}
        </button>
    {:else}
        <div class="library-tile" role="group" aria-label={model.download.filename}>{@render label()}</div>
    {/if}
    {#if !model.download.phase.isComplete && model.showsPrimaryActionButton}
        <button
            type="button"
            class="chrome-button library-tile-action"
            aria-label={presentation.primaryAction.title}
            onclick={() => model.runPrimaryAction()}
            {@attach ChromeButtonPress.surface}
            {@attach CommandTooltip.of(() => ({ title: presentation.primaryAction.title }))}
        >
            <SymbolIcon name={presentation.primaryAction.symbol} size={14} />
        </button>
    {/if}
</div>

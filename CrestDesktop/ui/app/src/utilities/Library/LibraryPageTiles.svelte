<script lang="ts">
    import { FitsLayout } from "../../guide/FitsLayout.svelte";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import { ChromeButtonPress } from "../../shell/ChromeButtonPress";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { LibraryPage } from "./LibraryPage";
    import { LibraryText } from "./LibraryText";
    import "./library.css";

    /**
     * The Library's pages as tiles under its search, as the Mac's
     * SpaceSidebarLibraryPageTiles: each opens somewhere of its own, as the
     * mark at its end says, and the Library stays open beside it. A sidebar
     * too narrow for their names shows their symbols, as ViewThatFits does.
     */
    let { session }: { session: Session } = $props();

    const fits = new FitsLayout();
</script>

{#snippet tiles(showsTitles: boolean, probe: boolean)}
    {#each LibraryPage.all as page (page.name)}
        <button
            type="button"
            class={["chrome-button library-page-tile", showsTitles && "titled"]}
            data-testid={probe ? undefined : `library-page-${page.name}`}
            aria-label={page.title}
            tabindex={probe ? -1 : undefined}
            onclick={() => page.open(session)}
            {@attach ChromeButtonPress.surface}
            {@attach CommandTooltip.of(() => ({ title: page.title }))}
        >
            <SymbolIcon name={page.symbol} size={14} />
            {#if showsTitles}
                <span class="library-page-title">{page.title}</span>
                <SymbolIcon name="arrow.up.right" size={9} strokeWidth={2.5} class="library-page-mark" />
            {/if}
        </button>
    {/each}
{/snippet}

<div
    class="library-page-tiles"
    role="group"
    aria-label={LibraryText.pages}
    {@attach (element) => fits.attachRoom(element)}
>
    {@render tiles(fits.fits, false)}
    <div class="library-fits-probe" aria-hidden="true" inert {@attach (element) => fits.attachProbe(element)}>
        {@render tiles(true, true)}
    </div>
</div>

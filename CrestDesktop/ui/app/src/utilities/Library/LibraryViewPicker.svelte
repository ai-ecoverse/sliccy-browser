<script lang="ts">
    import { UtilitySurface } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { UtilityCommands } from "../UtilityCommands";
    import type { UtilityPresentation } from "../UtilityPresentation.svelte";
    import { LibraryText } from "./LibraryText";
    import "./library.css";

    /**
     * BrowserLibraryViewPicker: under the Library's pages, the views it lists
     * as symbols sharing the well equally, the chosen one on the selected
     * tab's surface, which glides to the view chosen next. The well is the
     * pane's, in the Space's colours.
     */
    let {
        presentation,
        surface,
    }: {
        /** The window's Library, which a segment shows another view of. */
        presentation: UtilityPresentation;
        /** The view shown. */
        surface: UtilitySurface;
    } = $props();

    const chosen = $derived(presentation.libraryViews.indexOf(surface));
</script>

<div
    class="library-view-picker"
    role="group"
    aria-label={LibraryText.views}
    style:--library-view-count={presentation.libraryViews.length}
    style:--library-view-chosen={chosen}
>
    <span class="library-view-glide" aria-hidden="true"><span class="row-selection"></span></span>
    {#each presentation.libraryViews as view (view.name)}
        {@const selected = view === surface}
        <!-- The Library's own keys close it whichever view it shows, so All names none. -->
        <button
            type="button"
            class={["library-view-segment", selected && "selected"]}
            data-testid={`library-view-${view.name}`}
            aria-label={view.libraryViewTitle}
            aria-pressed={selected}
            onclick={() => presentation.present(view)}
            {@attach CommandTooltip.of(() => ({
                command: UtilityCommands.showing(view),
                title: view.libraryViewTitle,
                showsKeys: !selected && view !== UtilitySurface.library,
            }))}
        >
            <SymbolIcon name={view.symbol} size={16} />
        </button>
    {/each}
</div>

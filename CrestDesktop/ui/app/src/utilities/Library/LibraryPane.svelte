<script lang="ts">
    import { untrack } from "svelte";

    import type { SpaceState } from "@crest/contracts";

    import type { Downloads } from "../../Downloads.svelte";
    import type { Session } from "../../Session";
    import type { CoreMenuPresenter } from "../../shell/ContextMenu/CoreMenuPresenter";
    import { SpacePickerTone } from "../../spaces/SpacePickerTone";
    import { UtilityListModel } from "../UtilityListModel.svelte";
    import type { UtilityPresentation } from "../UtilityPresentation.svelte";
    import LibraryBlankState from "./LibraryBlankState.svelte";
    import LibraryFilters from "./LibraryFilters.svelte";
    import LibraryPageTiles from "./LibraryPageTiles.svelte";
    import LibrarySearch from "./LibrarySearch.svelte";
    import LibraryViewPicker from "./LibraryViewPicker.svelte";
    import "./library.css";

    /**
     * A Space's Library in place of its tabs, as the Mac's
     * SpaceSidebarUtilityContent: the tiles of the Library's pages, the row
     * that picks what it lists, then the view's filters and list, in rows or
     * tiles, or what to say when there is nothing to list. Another view
     * slides in as another Space does, its filters with it. Its search stands where the
     * address field does, above the Space's pages, so it stays put while they
     * move; with the address bar on top of the page it heads the Library
     * instead. A click on the list's blank space puts the Library away.
     */
    let {
        session,
        presentation,
        space,
        downloads,
        menus,
        live,
        showsSearch,
    }: {
        session: Session;
        /** The window's Library: the view open, and the search and filter its Spaces share. */
        presentation: UtilityPresentation;
        space: SpaceState;
        downloads: Downloads | null;
        /** The window's menus, which the filter menu and the rows' open on. */
        menus: CoreMenuPresenter;
        /** Whether the Space is the one the window shows, not a page beside it. */
        live: boolean;
        /** Whether the search heads the list, where no address field gives it its place. */
        showsSearch: boolean;
    } = $props();

    const list = new UtilityListModel(
        untrack(() => session),
        untrack(() => presentation),
        untrack(() => space),
        untrack(() => downloads),
        untrack(() => menus),
        () => live,
    );
    /** The Space picker's well, which the view picker and the filters' chips lie in. */
    const well = $derived(SpacePickerTone.over(session.paints.toneOf(space).readsLight).wellFill);
</script>

<!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
<section
    class="library-pane"
    aria-label={list.surface.title}
    data-testid="library-pane"
    data-gathers={list.surface.gathersLists || undefined}
    style:--library-well={well}
    onkeydown={(event) => list.dismissFromKey(event)}
>
    {#if showsSearch}
        <LibrarySearch {presentation} {space} />
    {/if}
    <LibraryPageTiles {session} />
    <LibraryViewPicker {presentation} surface={list.surface} />
    <div class="library-bodies">
        {#key list.surface}
            <div
                class="library-body"
                in:UtilityListModel.slide={list.slideIn()}
                out:UtilityListModel.slide={list.slideOut()}
            >
                <LibraryFilters {list} {session} {presentation} />
                {#if list.body}
                    {@const body = list.body}
                    <body.component {...body.props} />
                {:else}
                    <LibraryBlankState {list} />
                {/if}
            </div>
        {/key}
    </div>
</section>

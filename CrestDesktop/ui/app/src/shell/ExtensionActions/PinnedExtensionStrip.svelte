<script lang="ts">
    import { untrack } from "svelte";

    import type { SpaceState } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import type { CoreMenuPresenter } from "../ContextMenu/CoreMenuPresenter";
    import ActionArtwork from "./ActionArtwork.svelte";
    import { ExtensionActionMenus } from "./ExtensionActionMenus";
    import { ExtensionActions } from "./ExtensionActions.svelte";
    import { PinnedExtensionDrag } from "./PinnedExtensionDrag.svelte";

    /**
     * The Mac's BrowserPinnedExtensionStrip in the sidebar: the Space's pinned
     * actions above its tabs, each a 24-point tile that runs it, on the same
     * surface as the address field, shown only while it holds any.
     */
    let {
        session,
        menus,
        space,
        pageId,
        pageKey,
        live,
    }: {
        session: Session;
        /** The window's menus, which an action's own opens on. */
        menus: CoreMenuPresenter;
        space: SpaceState;
        pageId: string | null;
        pageKey: string;
        live: boolean;
    } = $props();

    // A window's session is its own for as long as it is open.
    const actionMenus = new ExtensionActionMenus(
        untrack(() => session),
        untrack(() => menus),
    );
    const drag = new PinnedExtensionDrag(
        untrack(() => session),
        {
            get space() {
                return space;
            },
            get live() {
                return live;
            },
            get pinned() {
                return actions.pinnedHere;
            },
        },
    );
    const actions = untrack(
        () =>
            new ExtensionActions(session, {
                get spaceId() {
                    return live ? space.id : null;
                },
                get profileId() {
                    return space.profileId;
                },
                get pageId() {
                    return pageId;
                },
                get pageKey() {
                    return pageKey;
                },
            }),
    );
    const pinned = $derived(actions.pinnedHere);
</script>

{#if pinned.length > 0}
    <!-- The tiles run left to right in every language, as on the Mac. -->
    <div
        class={["extension-strip", drag.strip.glides && "glides"]}
        dir="ltr"
        role="toolbar"
        aria-label="Pinned Extensions"
        data-extension-space={space.id}
    >
        {#each pinned as action, slot (action.id)}
            <button
                type="button"
                class={["extension-tile", !action.enabled && "unavailable", drag.strip.carries(slot) && "carried"]}
                style:translate={drag.position(slot)}
                data-extension-pin={action.id}
                aria-label={action.name}
                onpointerdown={(event) => drag.begin(event, slot)}
                onclick={(event) =>
                    drag.strip.pointer.activates(event) &&
                    void actions.run(action, pageId, event.currentTarget.getBoundingClientRect())}
                oncontextmenu={(event) => void actionMenus.open(event, space, action, () => pageId)}
                {@attach CommandTooltip.of(() => ({ title: action.name }))}
            >
                <ActionArtwork {action} size={16} />
            </button>
        {/each}
    </div>
{/if}

<style>
    .extension-tile {
        touch-action: pan-y;
    }

    .glides > .extension-tile:not(.carried) {
        transition:
            translate var(--crest-drag-source-duration) var(--crest-drag-source-easing),
            background-color 100ms ease-in-out;
    }

    .extension-tile.carried {
        position: relative;
        z-index: 1;
        cursor: grabbing;
    }

    @media (prefers-reduced-motion: reduce) {
        .glides > .extension-tile:not(.carried) {
            transition: background-color 100ms ease-in-out;
        }
    }
</style>

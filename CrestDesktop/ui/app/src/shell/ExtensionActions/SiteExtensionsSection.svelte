<script lang="ts">
    import { untrack } from "svelte";

    import type { ExtensionAction, SpaceState } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { CoreMenuPresenter } from "../ContextMenu/CoreMenuPresenter";
    import ActionArtwork from "./ActionArtwork.svelte";
    import { SiteExtensionDrag } from "./SiteExtensionDrag.svelte";
    import { type SiteExtensionInstall, SiteExtensions } from "./SiteExtensions.svelte";

    /**
     * The Mac's BrowserSiteExtensionsSection in Site Controls: every extension
     * that acts on the page, four to a row in as many rows as they need, in the
     * order the person left them. A click runs one; a drag moves it along the
     * grid; its pin shows on hover. A Chrome Web Store page adds a tile that
     * installs its extension.
     */
    let {
        session,
        menus,
        space,
        pageId,
        pageKey,
        prepared,
        install,
        onRun,
    }: {
        session: Session;
        /** The window's menus, which an action's own opens on. */
        menus: CoreMenuPresenter;
        space: SpaceState;
        pageId: string;
        pageKey: string;
        prepared: readonly ExtensionAction[];
        install: SiteExtensionInstall | null;
        /** Puts Site Controls away before an action runs, so its popup opens over the page. */
        onRun: (run: () => void) => void;
    } = $props();

    const extensions = untrack(
        () =>
            new SiteExtensions(
                {
                    get space() {
                        return space;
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
                    get onRun() {
                        return onRun;
                    },
                },
                session,
                menus,
                prepared,
            ),
    );
    const drag = extensions.drag;
    const preview = $derived(drag.preview);
    const { reflow } = SiteExtensionDrag;
</script>

{#if extensions.ordered.length || install}
    <div class={["site-extensions-grid", preview && "dragging"]} data-site-extensions>
        {#each drag.shown as action (action.id)}
            {@const pin = extensions.pinTitle(action)}
            <div class={["site-extension", preview?.tile.id === action.id && "gap"]} data-site-extension animate:reflow>
                <button
                    type="button"
                    class={["site-extension-action", !action.enabled && "unavailable"]}
                    aria-label={action.name}
                    onpointerdown={(event) => drag.begin(event, action)}
                    onclick={(event) => extensions.run(event, action)}
                    oncontextmenu={(event) => extensions.menu(event, action)}
                    {@attach CommandTooltip.of(() => ({ title: action.name }))}
                >
                    <ActionArtwork {action} size={18} />
                </button>
                <button
                    type="button"
                    class={["site-extension-pin", action.pinned && "pinned"]}
                    aria-label={pin}
                    onclick={() => void extensions.pin(action)}
                    {@attach CommandTooltip.of(() => ({ title: pin }))}
                >
                    <SymbolIcon name={action.pinned ? "pin.fill" : "pin"} size={9} />
                </button>
            </div>
        {/each}
        {#if install}
            <button
                type="button"
                class="site-extension-action"
                aria-label={install.title}
                onclick={install.run}
                {@attach CommandTooltip.of(() => ({ title: install.title }))}
            >
                <SymbolIcon name="plus.app" size={16} />
            </button>
        {/if}
        {#if preview}
            <div
                class="site-extension-action lift"
                aria-hidden="true"
                style:width={`${preview.frame.width}px`}
                style:translate={`${preview.frame.x}px ${preview.frame.y}px`}
            >
                <ActionArtwork action={preview.tile} size={18} />
            </div>
        {/if}
    </div>
{/if}

<style>
    .site-extensions-grid {
        position: relative;
        display: grid;
        grid-template-columns: repeat(4, minmax(0, 1fr));
        gap: var(--site-control-gap);
    }

    .site-extension {
        position: relative;
    }

    .site-extension .site-extension-action {
        touch-action: none;
    }

    /* The place a lifted tile would land in, as the Mac's gap. */
    .gap > * {
        visibility: hidden;
    }

    .gap {
        border-radius: var(--crest-radius-control);
        background: color-mix(in srgb, var(--site-tile) 50%, transparent);
    }

    .dragging .site-extension-pin {
        display: none;
    }

    .lift {
        position: absolute;
        inset: 0 auto auto 0;
        z-index: 2;
        pointer-events: none;
        scale: 1.05;
        background: linear-gradient(var(--site-tile), var(--site-tile)), var(--prompt-surface);
        box-shadow:
            0 0 0 1px var(--prompt-border),
            var(--crest-elevation-lifted);
    }
</style>

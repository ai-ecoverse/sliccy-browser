<script lang="ts">
    import { untrack } from "svelte";

    import { type ExtensionAction, SiteControlLabel, type SpaceState } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { CoreMenuPresenter } from "../ContextMenu/CoreMenuPresenter";
    import ActionArtwork from "./ActionArtwork.svelte";
    import { type SiteExtensionInstall, SiteExtensions } from "./SiteExtensions.svelte";

    /**
     * Site Controls' Extensions page, as the Mac's `ChromiumExtensionsPage`
     * draws it: every extension that acts on the page, in the person's order,
     * which runs from its row and whose context menu holds the rest, then
     * Install Extension on a Chrome Web Store page, and Manage Extensions.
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
        onManage,
    }: {
        session: Session;
        menus: CoreMenuPresenter;
        space: SpaceState;
        pageId: string;
        pageKey: string;
        prepared: readonly ExtensionAction[];
        install: SiteExtensionInstall | null;
        onRun: (run: () => void) => void;
        onManage: () => void;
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
</script>

{#if extensions.ordered.length}
    <section class="site-control-section" aria-label={SiteControlLabel.onThisPage.text}>
        <h3 class="site-control-caps">{SiteControlLabel.onThisPage.text}</h3>
        <div class="site-control-card rows">
            {#each extensions.ordered as action (action.id)}
                {@const pin = extensions.pinTitle(action)}
                <div class="extension-row">
                    <button
                        type="button"
                        class="site-control-row"
                        disabled={!action.enabled}
                        onclick={(event) => extensions.run(event, action)}
                        oncontextmenu={(event) => extensions.menu(event, action)}
                    >
                        <ActionArtwork {action} size={glyphs.row.size + 4} />
                        <span class="words">
                            <span class="name">{action.name}</span>
                            {#if action.pinned}<small>{SiteControlLabel.pinnedToToolbar.text}</small>{/if}
                        </span>
                    </button>
                    <button
                        type="button"
                        class={["pin", action.pinned && "pinned"]}
                        aria-label={pin}
                        aria-pressed={action.pinned}
                        onclick={() => void extensions.pin(action)}
                        {@attach CommandTooltip.of(() => ({ title: pin }))}
                    >
                        <SymbolIcon name={action.pinned ? "pin.fill" : "pin"} role={glyphs.compactControl} />
                    </button>
                </div>
            {/each}
        </div>
    </section>
{/if}
<div class="site-control-card rows">
    {#if install}
        <button type="button" class="site-control-row" onclick={install.run}>
            <SymbolIcon name="plus.app" role={glyphs.row} />
            <span class="words">{install.title}</span>
        </button>
    {/if}
    <button type="button" class="site-control-row manage" onclick={onManage}>
        <SymbolIcon name="puzzlepiece.extension" role={glyphs.row} />
        <span class="words">{SiteControlLabel.manageExtensions.text}</span>
    </button>
</div>

<style>
    .extension-row {
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
    }

    .words {
        display: flex;
        flex-direction: column;
        flex: 1;
        min-width: 0;
    }

    .name {
        overflow: hidden;
        white-space: nowrap;
        text-overflow: ellipsis;
    }

    small {
        color: var(--prompt-ink-secondary);
        font: var(--crest-type-metadata);
    }

    .manage {
        color: var(--site-accent);
    }

    .pin {
        display: grid;
        flex: none;
        place-items: center;
        width: var(--crest-layout-site-controls-chip-height);
        height: var(--crest-layout-site-controls-chip-height);
        border-radius: var(--site-control-row-radius);
        color: var(--prompt-ink-secondary);
    }

    .pin:hover {
        background: var(--site-tile-hover);
    }

    .pin.pinned {
        color: var(--site-accent);
    }
</style>

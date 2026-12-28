<script lang="ts">
    import { untrack } from "svelte";

    import { type LayoutSpaceColumn, MeasureSpaceColumn, SidebarLabel, type SpaceState } from "@crest/contracts";
    import { motion } from "@crest/design";

    import { Timed } from "../animation/Timed";
    import { CoreAnswer } from "../core/CoreAnswer.svelte";
    import { CommandTooltip } from "../keys/CommandTooltip.svelte";
    import type { Session } from "../Session";
    import { RovingFocus } from "../shell/RovingFocus";
    import { SpaceSymbolArtwork } from "./SpaceIdentity";

    /**
     * A rail's Space switcher, as the Mac's: each Space's crest one above the
     * other, as many as the core's column shows, the rest a scroll away with
     * the ends fading. One plate travels to the Space shown.
     */
    let {
        session,
        spaces,
        selectedId,
        onSelect,
        onCrestMenu,
    }: {
        session: Session;
        spaces: readonly SpaceState[];
        selectedId: string;
        onSelect: (spaceId: string) => void;
        onCrestMenu: (spaceId: string, event: MouseEvent) => void;
    } = $props();

    const measured = new CoreAnswer(
        untrack(() => session),
        () => MeasureSpaceColumn({ spaces: spaces.length }),
    );
    const column: LayoutSpaceColumn | null = $derived(measured.current);
    const selected = $derived(spaces.findIndex((space) => space.id === selectedId));
</script>

{#if column}
    <div
        class={["space-column", spaces.length > column.shown && "fades"]}
        style:height="{column.height}px"
        style:--space-column-cell="{column.cell}px"
        style:--space-column-spacing="{column.spacing}px"
        style:--space-column-fade="{column.fade}px"
    >
        {#if selected >= 0}
            <span
                class="space-column-plate"
                aria-hidden="true"
                style:translate="0px {selected * (column.cell + column.spacing)}px"
                style:transition={Timed.transitionStyle("translate", motion.spaceSwipe)}
            ></span>
        {/if}
        <div
            class="space-column-list"
            role="tablist"
            aria-orientation="vertical"
            aria-label={SidebarLabel.spaces.text}
            {@attach RovingFocus.spaces.attach()}
        >
            {#each spaces as space (space.id)}
                {@const { name, look, paint, symbol, requiresAuthentication: locked } = space.settings}
                <button
                    type="button"
                    class="space-column-cell"
                    role="tab"
                    tabindex="-1"
                    aria-label={name}
                    aria-selected={space.id === selectedId}
                    data-space-id={space.id}
                    data-space={space.id === selectedId ? undefined : space.id}
                    {@attach space.id === selectedId && ((cell) => cell.scrollIntoView({ block: "nearest" }))}
                    onclick={() => onSelect(space.id)}
                    oncontextmenu={(event) => onCrestMenu(space.id, event)}
                    {@attach CommandTooltip.of(() => ({ title: name }))}
                >
                    <SpaceSymbolArtwork {symbol} branding={look} {paint} {locked} size={20} lockSize={6} />
                </button>
            {/each}
        </div>
    </div>
{/if}

<style>
    .space-column {
        position: relative;
        width: var(--space-column-cell);
        margin-inline: auto;
        overflow: hidden auto;
        scrollbar-width: none;
    }

    .space-column.fades {
        mask-image: linear-gradient(
            transparent,
            black var(--space-column-fade),
            black calc(100% - var(--space-column-fade)),
            transparent
        );
    }

    .space-column-list {
        position: relative;
        display: flex;
        flex-direction: column;
        gap: var(--space-column-spacing);
    }

    .space-column-cell,
    .space-column-plate {
        width: var(--space-column-cell);
        height: var(--space-column-cell);
        border-radius: var(--crest-radius-control);
    }

    .space-column-cell {
        flex: none;
        display: grid;
        place-items: center;
    }

    .space-column-plate {
        position: absolute;
        top: 0;
        left: 0;
        background: rgb(var(--primary-rgb) / var(--crest-opacity-selection));
    }
</style>

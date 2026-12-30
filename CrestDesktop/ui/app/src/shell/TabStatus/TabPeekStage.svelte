<script lang="ts">
    import type { Snippet } from "svelte";
    import { untrack } from "svelte";

    import { DesignTabPeekPose } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import TabPeekCard from "./TabPeekCard.svelte";
    import { TabPeekPresentation } from "./TabPeekPresentation.svelte";
    import type { TabStatusPresentation } from "./TabStatusPresentation.svelte";

    /**
     * A tab's own icon and, while the tab has a Peek, the peeked site's: it
     * rises out from behind, comes forward, and settles in front as the tab's
     * own moves down and back, as the Mac's `BrowserTabPeekIcon`. Pressing it
     * shows the Peek.
     */
    interface TabPeekStageProps {
        readonly session: Session;
        readonly status: TabStatusPresentation;
        readonly size: number;
        /** The tab's own icon. */
        readonly children: Snippet;
    }

    let { session, status, size, children }: TabPeekStageProps = $props();

    const peek = new TabPeekPresentation({
        session: untrack(() => session),
        get status() {
            return status;
        },
    });
    const front = $derived(peek.arrangement.front);
</script>

<span
    class="tab-icon-stage"
    style:--peek-size="{size}px"
    style:--peek-corner="{size * DesignTabPeekPose.cornerShare}px"
    style:--peek-icon-share={DesignTabPeekPose.iconShare}
>
    <span class="own" {@attach (element) => peek.holdOwn(element)}>{@render children()}</span>
    {#if peek.shown}
        <span class="card" {@attach (element) => peek.bringIn(element)}>
            {#key peek.shown}
                <TabPeekCard icon={peek.shown.icon} {size} />
            {/key}
        </span>
    {/if}
    {#if status.peek && status.mark}
        <button
            type="button"
            tabindex="-1"
            data-roving-action
            class="press"
            style:--peek-scale={front.scale}
            style:left="{(0.5 + front.x) * 100}%"
            style:top="{(0.5 + front.y) * 100}%"
            aria-label={status.mark.action.title}
            data-testid="tab-status-badge"
            onpointerdown={(event) => status.hold(event)}
            onkeydown={(event) => status.keyDown(event)}
            onclick={(event) => status.press(event)}
            {@attach CommandTooltip.of(() => ({ title: status.mark?.title }))}
        ></button>
    {/if}
</span>

<style>
    .tab-icon-stage {
        position: relative;
        z-index: 1;
        flex: none;
        display: grid;
        isolation: isolate;
    }

    .own {
        display: grid;
    }

    .card {
        position: absolute;
        inset: 0;
        margin: auto;
        width: var(--peek-size);
        height: var(--peek-size);
        border-radius: var(--peek-corner);
        pointer-events: none;
    }

    .press {
        position: absolute;
        z-index: 2;
        width: calc(var(--peek-size) * var(--peek-scale));
        height: calc(var(--peek-size) * var(--peek-scale));
        border: 0;
        border-radius: calc(var(--peek-corner) * var(--peek-scale));
        corner-shape: squircle;
        padding: 0;
        background: none;
        transform: translate(-50%, -50%);
        cursor: default;
        -webkit-app-region: no-drag;
    }

    /* The press answers a little past the icon, as a corner badge does. */
    .press::before {
        content: "";
        position: absolute;
        inset: -3px;
    }

    .press:hover {
        background: rgb(var(--primary-rgb) / var(--crest-opacity-hover));
    }
</style>

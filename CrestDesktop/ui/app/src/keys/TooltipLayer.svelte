<script lang="ts">
    import { entranceScale, motion } from "@crest/design";

    import { Presence } from "../animation/Presence";
    import KeyCaps from "./KeyCaps.svelte";
    import { TooltipPresenter } from "./TooltipPresenter.svelte";

    /**
     * The window's one tooltip over everything in it, as the Mac's
     * `CrestTooltipBubble`: a control's name and its keys on one line, and
     * under them why it is off now, if it says why. It takes no press and no
     * focus, and assistive technology reads the control instead.
     */
    const presenter = TooltipPresenter.shared;
</script>

<div class="tooltip-layer" aria-hidden="true" {@attach () => presenter.listen()}>
    {#if presenter.shown}
        {@const { tooltip, placement } = presenter.shown}
        {#key placement}
            <div
                class="tooltip"
                {@attach (bubble) => placement.place(bubble)}
                in:Presence.transition={{ pose: { opacity: 0, scale: entranceScale }, timing: motion.surface }}
            >
                <span class="tooltip-line">
                    <span class="tooltip-title">{tooltip.title}</span>
                    <KeyCaps caps={tooltip.caps} compact />
                </span>
                {#if tooltip.reason}<span class="tooltip-reason">{tooltip.reason}</span>{/if}
            </div>
        {/key}
    {/if}
</div>

<style>
    .tooltip-layer {
        position: fixed;
        inset: 0;
        z-index: 100;
        overflow: hidden;
        pointer-events: none;
    }

    .tooltip {
        position: absolute;
        display: grid;
        gap: var(--crest-space-extraExtraSmall);
        box-sizing: border-box;
        width: max-content;
        max-width: min(280px, calc(100vw - 2 * var(--crest-space-extraSmall)));
        padding: var(--crest-space-extraSmall) var(--crest-space-small);
        border-radius: var(--crest-radius-compact);
        background: var(--crest-flyout);
        color: var(--crest-display-ink);
        box-shadow:
            0 0 0 var(--crest-layout-hairline) var(--crest-divider),
            var(--crest-elevation-panel);
        font: var(--crest-type-note);
    }

    .tooltip-line {
        display: flex;
        align-items: center;
        gap: var(--crest-space-small);
        min-width: 0;
    }

    .tooltip-title {
        min-width: 0;
        overflow-wrap: anywhere;
    }

    .tooltip-line :global(.key-caps),
    .tooltip-reason {
        color: var(--crest-secondary-ink);
    }

    .tooltip-reason {
        font: var(--crest-type-metadata);
    }

    @media (forced-colors: active) {
        .tooltip {
            outline: 1px solid CanvasText;
            outline-offset: -1px;
        }
    }
</style>

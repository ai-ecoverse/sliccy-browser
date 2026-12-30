<script lang="ts">
    import { entranceScale, motion } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { PeekSiteIcon } from "../PeekSiteIcon.svelte";

    /**
     * The peeked site's icon on a small card of its own, as the Mac's
     * `BrowserTabPeekCard`. Until the icon is known a soft glow in the Space's
     * color stands in for it, and the icon comes up through the glow as it
     * fades into the card.
     */
    let { icon, size }: { icon: PeekSiteIcon; size: number } = $props();

    const arrival = { pose: { opacity: 0, scale: entranceScale, blur: 2 }, timing: motion.contentReveal };
    const waits = $derived(!icon.current && !icon.isMissing);
</script>

<span class="tab-peek-card" aria-hidden="true">
    {#if waits}
        <span class="glow" out:Presence.transition={{ pose: { opacity: 0 }, timing: motion.contentReveal }}></span>
    {/if}
    {#if icon.current}
        <img src={icon.current} alt="" in:Presence.transition={arrival} />
    {:else if icon.isMissing}
        <span class="globe" in:Presence.transition={arrival}>
            <SymbolIcon name="globe" size={size * 0.72} />
        </span>
    {/if}
</span>

<style>
    .tab-peek-card {
        position: absolute;
        inset: 0;
        display: grid;
        place-items: center;
        border-radius: inherit;
        corner-shape: squircle;
        background: var(--crest-brand-surface);
        filter: drop-shadow(0 0.6px 1.2px rgb(0 0 0 / 0.28));
    }

    .tab-peek-card::after {
        content: "";
        position: absolute;
        inset: 0;
        border: 0.75px solid rgb(var(--primary-rgb) / 0.14);
        border-radius: inherit;
        corner-shape: inherit;
    }

    .glow,
    img,
    .globe {
        grid-area: 1 / 1;
    }

    .glow {
        position: absolute;
        inset: 0;
        border-radius: inherit;
        corner-shape: inherit;
        background: radial-gradient(
            circle at 35% 30%,
            color-mix(in srgb, var(--chrome-accent) 12%, transparent),
            color-mix(in srgb, var(--chrome-accent) 50%, transparent) 80%
        );
    }

    img {
        width: calc(100% * var(--peek-icon-share));
        height: calc(100% * var(--peek-icon-share));
        object-fit: contain;
        border-radius: 20%;
    }

    .globe {
        display: grid;
        color: var(--fg-secondary);
    }
</style>

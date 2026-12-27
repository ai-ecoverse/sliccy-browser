<script lang="ts">
    import type { KeyCap } from "@crest/contracts";

    import { ShortcutKeys } from "../core/ShortcutKeys";

    /**
     * The keys of a shortcut, each in a box of its own, as the Mac's
     * `CrestKeyCaps`: in the order a person presses them, which no language
     * mirrors, read as one thing, and nothing for a command without keys.
     */
    let {
        caps,
        compact = false,
        quiet = false,
    }: {
        caps: readonly KeyCap[];
        /** Whether the keys stand in a line of small text, such as a tooltip's. */
        compact?: boolean;
        /** Whether the control the keys stand on names them already (`aria-keyshortcuts`). */
        quiet?: boolean;
    } = $props();
</script>

{#if caps.length > 0}
    <span
        class={["key-caps", compact && "compact"]}
        dir="ltr"
        role={quiet ? undefined : "img"}
        aria-label={quiet ? undefined : ShortcutKeys.spokenText(caps)}
        aria-hidden={quiet || undefined}
    >
        {#each caps as cap, index (index)}
            <span class="key-cap">{ShortcutKeys.capText(cap)}</span>
        {/each}
    </span>
{/if}

<style>
    .key-caps {
        --key-cap-side: var(--crest-layout-key-cap-size);
        display: inline-flex;
        flex: none;
        gap: var(--crest-space-extraExtraSmall);
        font: var(--crest-type-note);
    }

    .key-caps.compact {
        --key-cap-side: var(--crest-layout-compact-key-cap-size);
        font: var(--crest-type-metadata);
    }

    .key-cap {
        display: grid;
        place-items: center;
        box-sizing: border-box;
        min-width: var(--key-cap-side);
        height: var(--key-cap-side);
        padding-inline: var(--crest-space-extraSmall);
        border-radius: var(--crest-layout-key-cap-radius);
        background: color-mix(in srgb, currentColor calc(var(--crest-opacity-chrome-surface) * 100%), transparent);
        box-shadow: inset 0 0 0 var(--crest-layout-hairline)
            color-mix(in srgb, currentColor calc(var(--crest-opacity-border) * 100%), transparent);
        font-weight: 500;
        white-space: nowrap;
    }

    @media (forced-colors: active) {
        .key-cap {
            border: 1px solid;
        }
    }
</style>

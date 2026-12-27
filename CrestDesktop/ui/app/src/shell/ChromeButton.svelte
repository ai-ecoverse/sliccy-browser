<script lang="ts">
    import type { Snippet } from "svelte";
    import type { HTMLButtonAttributes } from "svelte/elements";

    import type { BrowserCommand } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../keys/CommandTooltip.svelte";
    import SymbolIcon from "../SymbolIcon.svelte";
    import { ChromeButtonPress } from "./ChromeButtonPress";

    /** One of the window's small symbol buttons. */
    let {
        symbol,
        children,
        label,
        command,
        keysActHere = true,
        onClick,
        disabled = false,
        pressed,
        hasPopup,
        className,
        role = glyphs.compactControl,
        size = role.size,
    }: {
        symbol?: string;
        children?: Snippet;
        label: string;
        /** The command it does the same as, whose keys its tooltip then shows beside its label. */
        command?: BrowserCommand;
        /** Whether the command's keys do it to what the button does. */
        keysActHere?: boolean;
        /** Hears the click with the button, for a menu that opens below it. */
        onClick?: (button: HTMLButtonElement, event: MouseEvent) => void;
        disabled?: boolean;
        pressed?: boolean;
        hasPopup?: HTMLButtonAttributes["aria-haspopup"];
        className?: string;
        role?: typeof glyphs.toolbar;
        /** The symbol's box. */
        size?: number;
    } = $props();
</script>

<button
    type="button"
    class={className ? `chrome-button ${className}` : "chrome-button"}
    aria-label={label}
    aria-haspopup={hasPopup}
    aria-pressed={pressed}
    {disabled}
    onclick={(event) => onClick?.(event.currentTarget, event)}
    {@attach ChromeButtonPress.surface}
    {@attach CommandTooltip.of(() => ({ command, title: label, showsKeys: keysActHere }))}
>
    {#if children}
        {@render children()}
    {:else if symbol}
        <SymbolIcon name={symbol} {role} {size} />
    {/if}
</button>

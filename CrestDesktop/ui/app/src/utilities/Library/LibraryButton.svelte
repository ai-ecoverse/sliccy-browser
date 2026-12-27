<script lang="ts">
    import { untrack } from "svelte";

    import { entranceScale, motion as tokens } from "@crest/design";

    import { Presence } from "../../animation/Presence";
    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { CoreMenuPresenter } from "../../shell/ContextMenu/CoreMenuPresenter";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { UtilityPresentation } from "../UtilityPresentation.svelte";
    import { LibraryButtonModel } from "./LibraryButtonModel.svelte";
    import type { LibraryCornerState } from "./LibraryCornerState.svelte";

    /**
     * The Library button, as the Mac's BrowserSidebarLibraryButton: it opens
     * the shown Space's Library in the sidebar or closes it. New files pile up
     * in place of its symbol, drawn above it with its badge by its corner
     * (LibraryCornerLayer), and it then opens the top one, or picks it up and
     * hands it on (DownloadPickUp). Wherever the window's layout places it, it
     * is this one control.
     */
    let {
        presentation,
        menus,
        corner,
    }: {
        /** The window's Library, which the button opens and closes. */
        presentation: UtilityPresentation;
        /** The window's menus, which the button's own opens on. */
        menus: CoreMenuPresenter;
        /** The button's corner: its pile of new files, its list and its badge. */
        corner: LibraryCornerState;
    } = $props();

    const button = new LibraryButtonModel(
        untrack(() => presentation),
        untrack(() => menus),
        untrack(() => corner),
    );
</script>

<button
    type="button"
    {@attach (element) => button.attachTrigger(element)}
    {@attach (element) => button.attachPickUp(element)}
    class={["chrome-button library-button", button.isOpen && "open"]}
    aria-label={button.ariaLabel}
    {...{ "aria-description": button.ariaDescription }}
    aria-expanded={button.ariaExpanded}
    data-testid="library-button"
    style:transform={button.transformStyle}
    onclick={() => button.activate()}
    onpointerenter={() => button.pointerOn(true)}
    onpointerleave={() => button.pointerOn(false)}
    onpointerdown={(event) => button.handlePointerDown(event)}
    onkeydown={(event) => button.handleKeyDown(event)}
    onkeyup={(event) => button.handleKeyUp(event)}
    onblur={() => button.handleBlur()}
    oncontextmenu={(event) => button.handleContextMenu(event)}
    {@attach CommandTooltip.of(() => ({ title: button.help }))}
>
    {#if button.showsSymbol}
        <span
            class="library-button-symbol"
            {@attach (node) => button.attachBounce(node)}
            transition:Presence.transition={{ pose: { scale: entranceScale, opacity: 0 }, timing: tokens.collection }}
        >
            <SymbolIcon name={button.symbol} size={16} strokeWidth={button.symbolStrokeWidth} />
        </span>
    {/if}
</button>

<script lang="ts">
    import { type BlockedPopupNotice, SiteControlLabel } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { ChromeButtonPress } from "../ChromeButtonPress";
    import type { SiteControlsPopover } from "./SiteControlsPopover.svelte";

    /**
     * The Site Controls trigger at the address field's trailing end, as the
     * Mac's BrowserSiteControlTrigger: in the warning tone, with a dot, while a
     * permission request waits under it or the page has a blocked pop-up to
     * tell of, and named for the request while one waits (lines 11-13, 56-62).
     */
    let {
        open,
        notice,
        waiting,
        controls,
        disabled = false,
    }: {
        open: boolean;
        notice: BlockedPopupNotice | null;
        waiting: boolean;
        controls: SiteControlsPopover;
        /** Whether the window shows no site to control, where the button stands outside the field. */
        disabled?: boolean;
    } = $props();

    const label = $derived(
        waiting ? SiteControlLabel.permissionWaiting.text : (notice?.triggerTitle ?? SiteControlLabel.controls.text),
    );
    const waits = $derived(waiting || notice !== null);
</script>

<button
    type="button"
    class={["site-control-trigger", open && "open", waits && "warning"]}
    aria-label={label}
    aria-expanded={open}
    aria-haspopup="dialog"
    {disabled}
    onpointerdown={(event) => controls.beginToggle(event)}
    onpointerup={(event) => controls.finishToggle(event)}
    onkeydown={(event) => controls.toggleFromKey(event)}
    onclick={(event) => controls.toggleFromActivation(event)}
    {@attach ChromeButtonPress.surface}
    {@attach CommandTooltip.of(() => ({ title: label }))}
>
    <SymbolIcon name="slider.horizontal.3" size={glyphs.addressSecurity.size} />
    {#if waits}<span class="site-control-dot" aria-hidden="true"></span>{/if}
</button>

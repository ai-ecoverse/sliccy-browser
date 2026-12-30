<script lang="ts">
    import type { Snippet } from "svelte";

    import {
        type AddressLines,
        BrowserCommand,
        type LayoutHeldButton,
        SidebarChromeLabel,
        SidebarLabel,
        type TabState,
    } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import { GlyphReplacement } from "../../palette/CommandPalette/GlyphReplacement";
    import RowIcon from "../../palette/CommandPalette/RowIcon.svelte";
    import SearchField from "../../palette/CommandPalette/SearchField.svelte";
    import { PaletteMorph } from "../../palette/PaletteMorph.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import type { TabIconInput } from "../../TabIconPresentation.svelte";
    import ChromeButton from "../ChromeButton.svelte";
    import type { ReaderModeControl } from "../ReaderMode/ReaderModeControl";
    import { AddressSecurityButton, SiteControlTrigger } from "../SiteControl";
    import { AddressHeldButtons } from "./AddressHeldButtons.svelte";
    import AddressSwap from "./AddressSwap.svelte";
    import type { AddressSiteSummary } from "./PageAddressModel.svelte";
    import TabIcon from "./TabIcon.svelte";

    /**
     * The shown tab's address, which opens the command palette to edit it, as
     * the Mac's sidebar address field does. In the top bar the editor lives here.
     * The site shows centred over the rest of its address. A live site puts its
     * lock in the leading slot and Site Controls in the trailing one; a tab
     * holding a page without one shows the lock or the search glyph instead.
     * While the page loads, the Space's accent fills the field from its leading
     * edge, the window's only loading indicator. Showing another Space, its
     * parts pop out and the new Space's pop in, as the Mac's BrowserAddressSwap.
     */
    let {
        space,
        address,
        displayAddress,
        route,
        oneLine,
        site,
        icon,
        tabs = [],
        reader = null,
        savePassword = null,
        reofferPassword,
        copyUrl,
        secure,
        resident,
        loading,
        accent,
        progress,
        activate,
        keysActHere = true,
        pageKeysActHere = true,
        held = AddressHeldButtons.usual,
        renderHeld,
    }: {
        /** The Space the field shows, whose change swaps its parts. */
        space: string;
        /** Whether this field supplies the address alongside its page controls. */
        address: string;
        displayAddress: AddressLines | null;
        /** The address's path as the device's address display shows it, or null. */
        route: string | null;
        /** Whether the path stands beside the site rather than under it. */
        oneLine: boolean;
        site: AddressSiteSummary | null;
        icon?: TabIconInput;
        tabs?: readonly TabState[];
        reader?: ReaderModeControl | null;
        savePassword?: string | null;
        reofferPassword?: () => void;
        copyUrl?: () => void;
        secure: boolean;
        /** Whether the shown tab holds a page, which an address alone does not make it. */
        resident: boolean;
        loading: boolean;
        accent: string;
        progress: number;
        activate?: () => void;
        /** Whether the window's keys act on the tab the field is for, as Open Location's and Reader's do. */
        keysActHere?: boolean;
        /** Whether the keys of a page's command act on that tab's page, rather than on a Peek over it. */
        pageKeysActHere?: boolean;
        /** The buttons the field holds, before the address or after it. */
        held?: readonly LayoutHeldButton[];
        /** Draws a held button that isn't one of the site's own. */
        renderHeld?: Snippet<[BrowserCommand]>;
    } = $props();

    const morph = PaletteMorph.withinWindow();
    let field = $state<HTMLDivElement>();
    const edit = $derived(morph?.edit && morph.edit.field === field ? morph.edit : null);
    const editingIcon = $derived(edit && !edit.closing && secure && !site?.connection?.isHazardous ? icon : undefined);
    // A Space showing only the prompt swaps nothing with another that does.
    const swap = $derived(address ? space : null);
    const readerState = $derived(reader?.state);
    const buttons = new AddressHeldButtons();
    const shown = $derived({
        hasControls: site !== null,
        needsControls: Boolean(site?.open || site?.waiting),
        copies: Boolean(copyUrl),
    });
</script>

{#snippet heldButtons(leads: boolean)}
    {#each held.filter((button) => button.leads === leads) as button (button.id)}
        <AddressSwap {swap} shows={buttons.shows(button, shown)} inert={!leads && !!edit}>
            {#snippet children(owner)}
                {#if button.command === BrowserCommand.copyPageLink}
                    <!-- An outgoing control keeps its slot during the fade and cannot copy the incoming Space. -->
                    <ChromeButton
                        symbol="link"
                        label="Copy URL"
                        command={BrowserCommand.copyPageLink}
                        keysActHere={pageKeysActHere}
                        className="address-copy-url"
                        onClick={() => owner === swap && copyUrl?.()}
                    />
                {:else if button.command.button?.view.asksForSite}
                    {#if site}
                        <SiteControlTrigger
                            open={site.open}
                            notice={site.notice}
                            waiting={site.waiting}
                            controls={site.controls}
                        />
                    {/if}
                {:else}
                    <div class="address-held">{@render renderHeld?.(button.command)}</div>
                {/if}
            {/snippet}
        </AddressSwap>
    {/each}
{/snippet}

<div
    role="group"
    bind:this={field}
    class:editing={!!edit && !edit.closing}
    style:--join-radius={edit?.closing || edit?.hidingResults ? edit.cornerRadius + "px" : undefined}
    class:joined={edit?.showsResults || edit?.hidingResults}
    class={["address-field", { "one-line": oneLine }]}
    data-address-space={space}
    style:--field-accent={accent}
    bind:clientWidth={buttons.width}
    onpointerenter={(event) => buttons.pointerEntered(event)}
    onpointerleave={() => buttons.pointerLeft()}
    onfocusin={() => buttons.focusEntered()}
    onfocusout={(event) => buttons.focusLeft(event)}
>
    <span class="address-progress" style:--load-fill={progress} class:filling={progress > 0} aria-hidden="true"></span>
    <AddressSwap {swap} shows={!!site || (resident && !!address)}>
        {#if editingIcon && edit?.selectedResult}
            {#key edit.selectedResult.id}
                <span class="address-glyph" transition:GlyphReplacement.show aria-hidden="true">
                    <RowIcon ranked={edit.selectedResult} {tabs} size={16} />
                </span>
            {/key}
        {:else if editingIcon}
            <span class="address-glyph" transition:GlyphReplacement.show aria-hidden="true">
                <TabIcon {...editingIcon} size={16} />
            </span>
        {:else}
            <span class="address-glyph" transition:GlyphReplacement.show>
                {#if site?.connection}
                    <AddressSecurityButton connection={site.connection} onReview={site.reviewCertificate} />
                {:else}
                    {#key secure}
                        <span transition:GlyphReplacement.show aria-hidden="true">
                            <SymbolIcon name={secure ? "lock.fill" : "magnifyingglass"} size={glyphs.badge.size} />
                        </span>
                    {/key}
                {/if}
            </span>
        {/if}
    </AddressSwap>
    {@render heldButtons(true)}
    <div class="address-text">
        <button
            type="button"
            inert={!!edit}
            class="address-summary"
            aria-label={SidebarChromeLabel.addressAndSearch.text}
            {...{ "aria-description": address ?? undefined }}
            aria-haspopup="dialog"
            aria-busy={loading || undefined}
            onclick={activate}
            {@attach CommandTooltip.of(() => ({ command: BrowserCommand.openLocation, showsKeys: keysActHere }))}
        >
            <AddressSwap {swap} shows>
                <span class={`address-domain${address ? "" : " placeholder"}`}>
                    {displayAddress?.domain ?? SidebarLabel.addressPrompt.text}
                </span>
                {#if route}
                    <span class="address-route">{route}</span>
                {/if}
            </AddressSwap>
        </button>
        {#if edit && !edit.closing}
            <div class="address-editor" role="group" {@attach edit.focus()} {@attach edit.follows(address)}>
                <SearchField model={edit.model} list={edit.list} embedded={false} inline {edit} />
            </div>
        {/if}
    </div>
    <AddressSwap {swap} shows={readerState?.canToggle ?? false} inert={!!edit}>
        {#if reader && readerState}
            <button
                type="button"
                class="address-reader"
                aria-label={readerState.actionTitle}
                aria-pressed={readerState.isActive}
                onclick={() => reader.toggle()}
                {@attach CommandTooltip.of(() => ({
                    command: BrowserCommand.toggleReaderMode,
                    title: readerState?.actionTitle,
                    showsKeys: keysActHere,
                }))}
            >
                <SymbolIcon name={readerState.symbol} size={glyphs.menu.size} />
            </button>
        {/if}
    </AddressSwap>
    <AddressSwap {swap} shows={!!savePassword} inert={!!edit}>
        {#if savePassword}
            <button
                type="button"
                class="address-reader"
                aria-label={savePassword}
                onclick={reofferPassword}
                {@attach CommandTooltip.of(() => ({ title: savePassword }))}
            >
                <SymbolIcon name="key.fill" size={glyphs.menu.size} />
            </button>
        {/if}
    </AddressSwap>
    {@render heldButtons(false)}
</div>

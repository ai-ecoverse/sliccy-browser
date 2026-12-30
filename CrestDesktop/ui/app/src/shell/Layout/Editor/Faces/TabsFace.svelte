<script lang="ts">
    import { BrowserCommand, LayoutForm, type TabState } from "@crest/contracts";

    import { SpaceIdentityIcon } from "../../../../spaces/SpaceIdentity";
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import TabIcon from "../../../Sidebar/TabIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The Space's tabs as the window lists them: under its name down a side, icons down a rail, and chips along a bar. */
    let { piece, form, contents }: LayoutFaceProps = $props();

    const settings = $derived(contents.space.settings);
    const isColumn = $derived(form === LayoutForm.column);
</script>

{#snippet row(tab: TabState)}
    {@const pageId = contents.pageOf(tab)}
    <span
        class={[
            "sidebar-row tab-row",
            tab.id === contents.shownTabId && "selected",
            !contents.isLoaded(tab) && "unloaded",
        ]}
    >
        <span class="row-selection"></span>
        <TabIcon session={contents.session} {tab} {pageId} size={18} />
        <span class="row-title">{tab.displayTitle}</span>
    </span>
{/snippet}

{#snippet newTab()}
    <span class="sidebar-row new-tab-row">
        <span class="row-glyph"><SymbolIcon name="plus" size={14} /></span>
        <span class="row-title">{BrowserCommand.newTab.title}</span>
    </span>
{/snippet}

<span class={["layout-face-tabs", form.name]}>
    {#if isColumn && !piece.hidesTitle}
        <span class="space-header">
            <span class="space-header-title">
                <span class="space-header-identity">
                    <span class="space-header-crest">
                        <SpaceIdentityIcon
                            symbol={settings.symbol}
                            branding={settings.look}
                            paint={settings.paint}
                            size={22}
                            takesTextColor={contents.session.paints.iconTakesTextColor(contents.space)}
                        />
                    </span>
                </span>
                <span class="space-name">{settings.name}</span>
            </span>
            <span class="layout-face-more"><SymbolIcon name="ellipsis" size={16} /></span>
        </span>
    {/if}
    <span class="tab-list">
        {#if contents.savedTabs.length > 0}
            <span class="tab-section">
                {#each contents.savedTabs as tab (tab.id)}{@render row(tab)}{/each}
            </span>
        {/if}
        <span class="tab-section current-tabs">
            {#if isColumn || contents.savedTabs.length > 0}
                <span class="current-tabs-divider"><span class="current-tabs-line"></span></span>
            {/if}
            {#if isColumn}{@render newTab()}{/if}
            {#each contents.currentTabs as tab (tab.id)}{@render row(tab)}{/each}
            {#if !isColumn}{@render newTab()}{/if}
        </span>
    </span>
</span>

<script lang="ts">
    import { untrack } from "svelte";

    import { PageAddressModel } from "../../Sidebar/PageAddressModel.svelte";
    import { SiteControlPanel, SiteControlTrigger } from "../../SiteControl";
    import type { LayoutButtonProps } from "../LayoutButtonProps";

    /** The page's Site Controls on a button of their own, which its requests then ask from. */
    let { pieces }: LayoutButtonProps = $props();

    const model = new PageAddressModel(
        untrack(() => pieces.session),
        {
            get space() {
                return pieces.space;
            },
            get worn() {
                return pieces.worn;
            },
            get page() {
                return pieces.page;
            },
            get tab() {
                return pieces.shownTab;
            },
            get focused() {
                return true;
            },
            get holdsSite() {
                return true;
            },
            get activate() {
                return undefined;
            },
        },
    );
    const site = $derived(model.addressSite);
</script>

<div class="site-controls-piece">
    <SiteControlTrigger
        open={site?.open ?? false}
        notice={site?.notice ?? null}
        waiting={site?.waiting ?? false}
        controls={model.popover}
        disabled={!site}
    />
    {#if model.showsSiteControlPanel && model.siteControlPage}
        <SiteControlPanel
            session={pieces.session}
            menus={pieces.menus}
            space={pieces.space}
            tab={pieces.shownTab}
            popover={model.popover}
            page={model.siteControlPage}
            reader={model.reader}
            notice={model.popupNotice}
            pageKeysActHere={pieces.keysActHere}
        />
    {/if}
</div>

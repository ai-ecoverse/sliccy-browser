<script lang="ts">
    import type { Snippet } from "svelte";
    import { untrack } from "svelte";

    import type { BrowserCommand, LayoutHeldButton, PageState, SpaceState, TabState } from "@crest/contracts";

    import type { Browsing } from "../../core/Browsing";
    import type { Session } from "../../Session";
    import type { CoreMenuPresenter } from "../ContextMenu/CoreMenuPresenter";
    import { SiteControlPanel } from "../SiteControl";
    import AddressField from "./AddressField.svelte";
    import { PageAddressModel } from "./PageAddressModel.svelte";

    let {
        session,
        menus,
        space,
        worn,
        page,
        tab,
        focused = true,
        pageKeysActHere = true,
        activate,
        held,
        asksForSite,
        renderHeld,
    }: {
        session: Session;
        /** The window's menus, which Site Controls' open on. */
        menus: CoreMenuPresenter;
        browsing: Browsing;
        space: SpaceState;
        /** The Space the field's chrome wears over a slide, whose lock hides the address as it sets off. */
        worn?: SpaceState;
        page: PageState | null;
        tab: TabState | undefined;
        focused?: boolean;
        /** Whether the keys of a page's command act on `page` while it is focused, rather than on a Peek over it. */
        pageKeysActHere?: boolean;
        activate?: () => void;
        /** The buttons the window's layout puts in the field. */
        held: readonly LayoutHeldButton[];
        /** Whether the page's requests ask from the field, rather than from a button elsewhere. */
        asksForSite: boolean;
        renderHeld: Snippet<[BrowserCommand]>;
    } = $props();

    const model = new PageAddressModel(
        untrack(() => session),
        {
            get space() {
                return space;
            },
            get worn() {
                return worn;
            },
            get page() {
                return page;
            },
            get tab() {
                return tab;
            },
            get focused() {
                return focused;
            },
            get holdsSite() {
                return asksForSite;
            },
            get activate() {
                return activate;
            },
        },
    );
</script>

<AddressField
    space={space.id}
    activate={() => model.activateAddress()}
    keysActHere={focused}
    pageKeysActHere={focused && pageKeysActHere}
    displayAddress={model.displayAddress}
    route={model.displayRoute}
    oneLine={model.inlinesRoute}
    address={model.address}
    site={model.addressSite}
    tabs={space.tabs}
    icon={tab ? { session, tab, pageId: page?.id ?? null } : undefined}
    reader={model.reader}
    savePassword={model.savePassword?.label ?? null}
    reofferPassword={() => model.reofferPassword()}
    copyUrl={model.offersCopyUrl ? () => void model.copyUrl().catch(() => undefined) : undefined}
    secure={model.secure}
    resident={!!page}
    loading={model.loading}
    progress={model.progress}
    accent="var(--chrome-accent)"
    {held}
    {renderHeld}
/>
{#if model.showsSiteControlPanel && model.siteControlPage}
    <SiteControlPanel
        {session}
        {menus}
        {space}
        {tab}
        popover={model.popover}
        page={model.siteControlPage}
        reader={model.reader}
        notice={model.popupNotice}
        {pageKeysActHere}
    />
{/if}

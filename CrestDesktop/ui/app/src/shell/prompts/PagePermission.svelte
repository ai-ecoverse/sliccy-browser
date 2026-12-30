<script lang="ts">
    import { untrack } from "svelte";

    import { Presence } from "../../animation/Presence";
    import type { Session } from "../../Session";
    import SitePermissionRequest from "../SiteControl/SitePermissionRequest.svelte";
    import { PagePermissionModel, type PagePermissionSource } from "./PagePermissionModel.svelte";
    import { WindowPrompts } from "./WindowPrompts.svelte";

    /**
     * What a Peek's or a Quick Window's page asks for its site, in the page's
     * top trailing corner, as the Mac's `BrowserPagePermissionCard` stands
     * there: the request Site Controls show for a tab's page, on a panel of
     * its own.
     */
    let { session, pageId, isCovered }: PagePermissionSource & { session: Session } = $props();

    const model = new PagePermissionModel(
        untrack(() => WindowPrompts.of(session)),
        {
            get pageId() {
                return pageId;
            },
            get isCovered() {
                return isCovered;
            },
        },
    );
</script>

{#if model.waiting}
    {#key model.waiting.promptId}
        <div
            class="crest-popover page-permission"
            role="alertdialog"
            tabindex="-1"
            aria-label={model.waiting.title}
            onfocusin={(event) => model.takeFocus(event, event.currentTarget)}
            onpointerdowncapture={(event) => model.holdEarly(event)}
            onclickcapture={(event) => model.holdEarly(event)}
            transition:Presence.transition|global={model.entrance}
        >
            <SitePermissionRequest waiting={model.waiting} />
        </div>
    {/key}
{/if}

<style>
    .page-permission {
        position: absolute;
        z-index: 4;
        inset-block-start: var(--crest-space-small);
        inset-inline-end: var(--crest-space-small);
        width: min(330px, calc(100% - 2 * var(--crest-space-small)));
        max-height: calc(100% - 2 * var(--crest-space-small));
        overflow: auto;
        --site-control-card-padding: var(--crest-space-medium);
        -webkit-app-region: no-drag;
    }
</style>

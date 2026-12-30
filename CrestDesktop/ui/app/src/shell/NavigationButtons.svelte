<script lang="ts">
    import type { PageState } from "@crest/contracts";

    import type { Browsing } from "../core/Browsing";
    import type { CoreMenuPresenter } from "./ContextMenu/CoreMenuPresenter";
    import HistoryStepButton from "./HistoryStepButton.svelte";
    import { NavigationButtonsModel } from "./NavigationButtonsModel.svelte";
    import { NavigationHistoryControl } from "./NavigationHistoryControl";
    import ReloadButton from "./ReloadButton.svelte";
    import { RovingFocus } from "./RovingFocus";

    /**
     * Back, forward, and reload or stop, for the page the window shows, as the
     * Mac's sidebar draws them at its top trailing side: thin chevrons and the
     * circular arrow at the Mac's 15-point symbol size in 30-point targets,
     * bright while they can act, which none can while the Space is locked. Back and Forward list their history when
     * right-clicked or held.
     */
    let {
        browsing,
        menus,
        windowId,
        page,
        keysActHere = true,
    }: {
        browsing: Browsing;
        menus: CoreMenuPresenter;
        windowId: string;
        page: PageState | null;
        /** Whether the window's keys act on `page`, as they do on the focused card of a split. */
        keysActHere?: boolean;
    } = $props();

    const model = new NavigationButtonsModel({
        get browsing() {
            return browsing;
        },
        get menus() {
            return menus;
        },
        get windowId() {
            return windowId;
        },
        get page() {
            return page && !browsing.hides(page) ? page : null;
        },
    });
</script>

<div class="navigation-toolbar" role="toolbar" aria-label={model.toolbarLabel} {@attach RovingFocus.toolbar.attach()}>
    {#each NavigationHistoryControl.all as control (control.direction.name)}
        <HistoryStepButton {model} {control} {keysActHere} />
    {/each}
    <ReloadButton {model} {keysActHere} />
</div>

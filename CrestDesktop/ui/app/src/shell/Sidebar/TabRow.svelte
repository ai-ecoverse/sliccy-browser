<script lang="ts" module>
    import type { CarryOnTab, TabState } from "@crest/contracts";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import type { Session } from "../../Session";
    import { PreviewState } from "../PreviewState.svelte";
    import type { SidebarElements } from "./SidebarElements";
    import type { SidebarModel } from "./SidebarModel.svelte";

    interface TabRowProps {
        readonly preview?: PreviewState;
        readonly session: Session;
        readonly sidebar?: SidebarModel;
        readonly tab: TabState;
        readonly pageId: string | null;
        readonly spaceId?: string;
        readonly onShowPeek?: () => void;
        /** Whether the tab is resident without a page: one of Crest's own views holds it, or it is the practice's. */
        readonly resident: boolean;
        readonly depth: number;
        /** Whether the row is a split's member, which its split's card already insets. */
        readonly inSplit: boolean;
        readonly selected: boolean;
        /** Whether the row's title is a field the person is renaming the tab in. */
        readonly renaming: boolean;
        /** The sidebar row this tab is; null for a split's member. */
        readonly rowId: string | null;
        /** The row registry when this tab belongs to the sidebar outline. */
        readonly elements?: SidebarElements;
        /** Whether the row draws itself selected for tab actions, and whether the selection holds it. */
        readonly marked: boolean;
        readonly held: boolean;
        /** Whether assistive technology hears the row as selected. */
        readonly announcedSelected: boolean;
        /** Whether a lift carries this tab now. */
        readonly lifted: boolean;
        /** Whether a lift would land just above this row. */
        readonly insertsBefore: boolean;
        /** What a lift aimed around this tab may make with it, or null while it aims elsewhere. */
        readonly drop: CarryOnTab | null;
        readonly onPress: (event: PointerEvent & { currentTarget: HTMLElement }) => void;
        readonly canActivate: (event: MouseEvent) => boolean;
        readonly onSelect: (event: MouseEvent | KeyboardEvent) => void;
        readonly onContextMenu: (event: MouseEvent) => void;
        /** The rename ended: with the title to keep, or null when cancelled. */
        readonly onRenamed: (title: string | null) => void;
    }
</script>

<script lang="ts">
    import { untrack } from "svelte";

    import { BrowserCommand } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../../SymbolIcon.svelte";
    import TabPeekStage from "../TabStatus/TabPeekStage.svelte";
    import TabStatusBadge from "../TabStatus/TabStatusBadge.svelte";
    import { TabStatusPresentation } from "../TabStatus/TabStatusPresentation.svelte";
    import TabStatusSurfaces from "../TabStatus/TabStatusSurfaces.svelte";
    import RenameField from "./RenameField.svelte";
    import { SidebarItem } from "./SidebarItem";
    import { SidebarRowMotion } from "./SidebarRowMotion.svelte";
    import TabDropParts from "./TabDropParts.svelte";
    import TabIcon from "./TabIcon.svelte";
    import { TabRowModel } from "./TabRowModel";

    let {
        session,
        sidebar,
        tab,
        pageId,
        spaceId,
        onShowPeek,
        resident,
        depth,
        inSplit,
        selected,
        renaming,
        rowId,
        elements,
        marked,
        held,
        announcedSelected,
        lifted,
        insertsBefore,
        drop,
        onPress,
        preview,
        canActivate,
        onSelect,
        onContextMenu,
        onRenamed,
    }: TabRowProps = $props();

    const status = new TabStatusPresentation({
        get session() {
            return session;
        },
        get pageId() {
            return pageId;
        },
        get spaceId() {
            return spaceId;
        },
        get tabId() {
            return tab.id;
        },
        get onShowPeek() {
            return onShowPeek;
        },
    });
    const model = new TabRowModel(
        untrack(() => session),
        {
            get sidebar() {
                return sidebar;
            },
            get tab() {
                return tab;
            },
            get pageId() {
                return pageId;
            },
            get resident() {
                return resident;
            },
            get renaming() {
                return renaming;
            },
            activates(event) {
                return canActivate(event);
            },
            select(event) {
                onSelect(event);
            },
        },
    );
    const action = $derived(model.action);
</script>

<div
    role={elements ? "treeitem" : "button"}
    tabindex="-1"
    class={`sidebar-row tab-row${selected ? " selected" : ""}${model.loaded ? "" : " unloaded"}${marked ? " unit-selected" : ""}${lifted ? " lifted" : ""}${insertsBefore ? " drop-before" : ""}`}
    class:favicon-returns={model.faviconReturns}
    style={SidebarRowMotion.placement(depth, inSplit)}
    style:--status-icon-size="{model.iconSize}px"
    data-row={rowId ?? undefined}
    data-motion-tab={tab.id}
    data-before-tab={rowId ? tab.id : undefined}
    {@attach elements ? elements.mount(SidebarItem.tab(tab.id)) : model.mountPreview}
    aria-selected={elements ? announcedSelected : undefined}
    aria-current={selected ? "page" : undefined}
    aria-label={tab.displayTitle}
    aria-busy={model.loading || undefined}
    {...{ "aria-description": status.description(model.loaded, false) }}
    onpointerdown={onPress}
    onclick={renaming ? undefined : (event) => model.click(event)}
    ondblclick={renaming ? undefined : (event) => model.doubleClick(event)}
    onkeydown={(event) => model.keyDown(event)}
    onauxclick={(event) => model.auxClick(event)}
    oncontextmenu={onContextMenu}
    {...(preview ?? PreviewState.shared).rowEvents(tab.id, "tab")}
>
    <span class="row-selection" aria-hidden="true"></span>
    <TabStatusSurfaces {status} />
    <TabPeekStage {session} {status} size={model.iconSize}>
        <TabIcon {session} {tab} {pageId} size={model.iconSize} hidden={status.replacesIcon} />
    </TabPeekStage>
    {#if model.showsSavedLocation}
        <span
            class="saved-location-indicator"
            aria-hidden="true"
            {@attach CommandTooltip.of(() => ({
                command: BrowserCommand.returnToSavedAddress,
                title: TabRowModel.savedLocationTitle,
                reason: TabRowModel.savedLocationHint,
                showsKeys: selected,
            }))}
        >
            /
        </span>
    {/if}
    <TabStatusBadge {status} />
    {#if renaming}
        <RenameField initial={tab.displayTitle} placeholder={model.renamePlaceholder} onDone={onRenamed} />
    {:else}
        <span class="row-title">{tab.displayTitle}</span>
    {/if}
    {#if action}
        <button
            type="button"
            class="row-close"
            data-roving-action
            aria-label={model.actionName(action)}
            onpointerdown={(event) => model.stopRowGesture(event)}
            onclick={(event) => model.actionClick(event, action)}
            ondblclick={(event) => model.stopRowGesture(event)}
            {@attach CommandTooltip.of(() => ({
                command: action?.command,
                title: action?.tooltip.text,
                showsKeys: selected && model.closesByKeys,
            }))}
        >
            <SymbolIcon name={action.symbol} role={glyphs.rowClose} />
        </button>
    {:else}
        <span
            class="row-close row-close-space"
            aria-hidden="true"
            onpointerdown={(event) => model.stopRowGesture(event)}
        ></span>
    {/if}
    {#if drop}
        <TabDropParts {drop} />
    {/if}
</div>

<style>
    .row-close-space {
        pointer-events: auto;
    }

    .saved-location-indicator {
        color: var(--fg-secondary);
    }

    .favicon-returns > :global(.tab-icon-stage .tab-icon) {
        cursor: pointer;
    }
</style>

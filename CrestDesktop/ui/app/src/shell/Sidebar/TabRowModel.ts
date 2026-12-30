import {
    PagePhase,
    SidebarChromeLabel,
    type SidebarTabAction,
    TabPlacement,
    type TabState,
    TextFormat,
} from "@crest/contracts";

import { SpecialKey } from "../../core/SpecialKey";
import type { Session } from "../../Session";
import { SidebarLayout } from "../SidebarLayout";
import type { SidebarModel } from "./SidebarModel.svelte";

/** Reactive state and handlers supplied to a sidebar tab row. */
export interface TabRowSource {
    readonly sidebar?: SidebarModel;
    readonly tab: TabState;
    readonly pageId: string | null;
    readonly resident: boolean;
    readonly renaming: boolean;
    activates(event: MouseEvent): boolean;
    select(event: MouseEvent | KeyboardEvent): void;
}

/**
 * Presentation helpers and keyboard/mouse dispatch for one sidebar tab row.
 * Holds no reactive state or effects so 500-tab lists stay allocation-light.
 */
export class TabRowModel {
    // #region Static Variables

    /** The tab's icon in its row. */
    private static readonly iconSelector = ".tab-icon";
    private static readonly trailingSlotSelector = ".row-close";

    /** What the mark on a tab away from its saved address says, as the Mac's BrowserTabSavedLocationIndicator. */
    public static readonly savedLocationTitle = "Away from saved location";
    public static readonly savedLocationHint = "Double-click to return to the saved URL";

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly source: TabRowSource;

    public get showsSavedLocation(): boolean {
        const { tab } = this.source;
        return !!this.source.sidebar && tab.placement === TabPlacement.saved && tab.isAwayFromSavedAddress;
    }

    /** Whether Close's keys, pressed now, close the row's tab while the window shows it. */
    public get closesByKeys(): boolean {
        return this.source.sidebar?.owner.closesShownTab ?? false;
    }

    public get faviconReturns(): boolean {
        const { state, workspaceId } = this.session;
        return (
            this.showsSavedLocation &&
            (state.workspaces.get(workspaceId)?.appPreferences.savedTabFaviconReturnsToSavedUrl ?? false)
        );
    }

    /** Whether the tab's page is resident or live in the engine. */
    public get loaded(): boolean {
        if (this.source.resident) return true;
        const id = this.source.pageId;
        return id !== null && this.session.state.pages.get(id)?.phase === PagePhase.live;
    }

    /** Whether the tab's page is currently loading. */
    public get loading(): boolean {
        const id = this.source.pageId;
        return id !== null && this.session.state.pages.get(id)?.live.isLoading === true;
    }

    /** The scaled icon size in CSS pixels for this row. */
    public get iconSize(): number {
        return SidebarLayout.rowIconSize * this.session.appearance.current.tabContentScale;
    }

    /** The rename field placeholder and accessible label. */
    public get renamePlaceholder(): string {
        return SidebarChromeLabel.tabName.text;
    }

    /** The button the core offers on this row, as in BrowserSidebarTabTrailingControl. */
    public get action(): SidebarTabAction | null {
        return this.source.sidebar?.tabControls.button(this.source.tab.id) ?? null;
    }

    // #endregion

    // #region Constructors

    /** Creates the lightweight presentation helper for a tab row in `session`. */
    public constructor(session: Session, source: TabRowSource) {
        this.session = session;
        this.source = source;
    }

    // #endregion

    // #region Actions - Interaction

    /** A preview row is independent of the sidebar's roving focus. */
    public mountPreview(element: HTMLElement): void {
        element.tabIndex = 0;
    }

    /** Activates the tab on Return or Space when the row itself holds focus. */
    public keyDown(event: KeyboardEvent): void {
        if (this.source.renaming || event.target !== event.currentTarget) return;
        if (!SpecialKey.returnKey.matches(event) && !SpecialKey.space.matches(event)) return;
        event.preventDefault();
        this.source.select(event);
    }

    /**
     * A click on the row selects the tab, except a click on the icon of a
     * saved tab that wandered from its saved address where the person chose
     * so in Tabs settings, which returns it there, as the Mac's
     * `BrowserSidebarTabActivationButton.faviconPrimaryClick` does.
     */
    public click(event: MouseEvent): void {
        if (this.ignoresTrailingClick(event)) return;
        if (
            TabRowModel.isOver(TabRowModel.iconSelector, event) &&
            this.faviconReturns &&
            this.source.activates(event) &&
            this.source.sidebar?.returnToSavedLocation(this.source.tab.id, event)
        )
            return;
        this.source.select(event);
    }

    /** A double-click on a saved row returns it even when its icon only selects it. */
    public doubleClick(event: MouseEvent): void {
        if (!this.ignoresTrailingClick(event) && this.showsSavedLocation)
            this.source.sidebar?.returnToSavedLocation(this.source.tab.id, event);
    }

    /** Whether `event` lies over what `selector` finds. The row holds the pointer from its press, so it is every click's target. */
    private static isOver(selector: string, { clientX, clientY }: MouseEvent): boolean {
        return !!document.elementFromPoint(clientX, clientY)?.closest(selector);
    }

    private ignoresTrailingClick(event: MouseEvent): boolean {
        const followsUnload = event.detail > 1 && this.source.sidebar?.tabControls.holdsDelete(this.source.tab.id);
        return TabRowModel.isOver(TabRowModel.trailingSlotSelector, event) || !!followsUnload;
    }

    /** Triggers middle-click handling when the auxiliary middle button is clicked. */
    public auxClick(event: MouseEvent): void {
        if (event.button === 1) this.source.sidebar?.tabControls.middleClick(this.source.tab.id);
    }

    /** The button's name includes the title visible on the row. */
    public actionName(action: SidebarTabAction): string {
        return TextFormat.shared.format(action.accessibleLabel.text, [this.source.tab.displayTitle]);
    }

    /** Prevents a press on the action from starting a drag or activating the tab. */
    public stopRowGesture(event: MouseEvent): void {
        event.stopPropagation();
    }

    /** Runs the displayed action for both pointer and keyboard presses. */
    public actionClick(event: MouseEvent, action: SidebarTabAction): void {
        this.stopRowGesture(event);
        const button = event.currentTarget;
        if (button instanceof HTMLElement && document.activeElement === button)
            button.parentElement?.focus({ preventScroll: true });
        this.source.sidebar?.tabControls.press(this.source.tab.id, action);
    }

    // #endregion
}

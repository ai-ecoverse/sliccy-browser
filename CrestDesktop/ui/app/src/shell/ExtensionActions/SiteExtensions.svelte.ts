import { type ExtensionAction, ExtensionChange, SiteControlLabel, type SpaceState } from "@crest/contracts";

import { ExtensionStore } from "../../ExtensionStore";
import type { Session } from "../../Session";
import type { CoreMenuPresenter } from "../ContextMenu/CoreMenuPresenter";
import { PointerHold } from "../PointerHold";
import { ExtensionActionMenus } from "./ExtensionActionMenus";
import { type ActionPresentation, type ExtensionActionContext, ExtensionActions } from "./ExtensionActions.svelte";
import { SiteExtensionDrag } from "./SiteExtensionDrag.svelte";

// #region Types

/** The extension a Chrome Web Store page lists, with the core's title for installing it. */
export interface SiteExtensionInstall {
    readonly title: string;
    readonly run: () => void;
}

interface SiteExtensionContext extends ExtensionActionContext {
    readonly space: SpaceState;
    /** Puts Site Controls away before an action runs, so its popup opens over the page. */
    readonly onRun: (run: () => void) => void;
}

// #endregion

/**
 * The page's extensions in Site Controls, as the Mac's `ChromiumExtensionStore`
 * offers them there: every one that acts on the page, in the order the person
 * left them on this device, then the rest as the page lists them; each runs
 * on a click and keeps its pin and menu.
 */
export class SiteExtensions {
    // #region Variables

    private readonly input: SiteExtensionContext;
    private readonly session: Session;
    private readonly actions: ExtensionActions;
    private readonly menus: ExtensionActionMenus;

    /** Moves a tile along the grid and keeps the order it leaves. */
    public readonly drag: SiteExtensionDrag<ActionPresentation>;

    /** Every action the page offers, in the person's order. */
    public readonly ordered: readonly ActionPresentation[];

    // #endregion

    // #region Constructors

    /** Draws the prepared actions for the current document, with its window's menus. */
    public constructor(
        input: SiteExtensionContext,
        session: Session,
        menus: CoreMenuPresenter,
        prepared: readonly ExtensionAction[],
    ) {
        this.input = input;
        this.session = session;
        this.menus = new ExtensionActionMenus(session, menus);
        this.actions = new ExtensionActions(session, input, prepared);
        this.drag = new SiteExtensionDrag(session, this);
        this.ordered = $derived(
            SiteExtensions.ordering(this.actions.onPage, session.state.siteControlExtensionOrder.extensionIds),
        );
    }

    // #endregion

    // #region Actions - Order

    /**
     * `actions` with those `ids` names first, in that order, then the rest in
     * their own, as the Mac's `ChromiumExtensionStore.siteControlActions` sorts them.
     */
    private static ordering(
        actions: readonly ActionPresentation[],
        ids: readonly string[],
    ): readonly ActionPresentation[] {
        if (!ids.length) return actions;
        const rank = new Map<string, number>();
        ids.forEach((id, index) => {
            if (!rank.has(id)) rank.set(id, index);
        });
        const last = ids.length;
        return actions
            .map((action, offset) => ({ action, offset, rank: rank.get(action.id) ?? last }))
            .sort((first, second) => first.rank - second.rank || first.offset - second.offset)
            .map(({ action }) => action);
    }

    // #endregion

    // #region Actions - Tiles

    /** The core's title for pinning or unpinning this tile. */
    public pinTitle(action: ActionPresentation): string {
        return (action.pinned ? SiteControlLabel.unpinExtension : SiteControlLabel.pinExtension).text;
    }

    /** Changes the pin through the core, then refreshes the visible action lists. */
    public async pin(action: ActionPresentation): Promise<void> {
        const change = action.pinned ? ExtensionChange.Unpin : ExtensionChange.Pin;
        if (await ExtensionStore.shared.change(this.session, this.input.space.id, action.id, change))
            ExtensionStore.shared.changedHere();
    }

    /** Opens the core's menu on the window's menu layer. */
    public menu(event: MouseEvent, action: ActionPresentation): void {
        void this.menus.open(event, this.input.space, action, () => this.input.pageId);
    }

    /**
     * Runs the action once Site Controls are away, its popup anchored where the
     * tile stood, unless the click ended a drag.
     */
    public run(event: MouseEvent & { currentTarget: Element }, action: ActionPresentation): void {
        if (!this.drag.strip.pointer.activates(event)) return;
        const bounds = event.currentTarget.getBoundingClientRect();
        const { pageId } = this.input;
        // The sidebar stays while the panel gives way to the popup.
        const release = PointerHold.extensionPopup.take();
        this.input.onRun(() => void this.actions.run(action, pageId, bounds).finally(release));
    }

    // #endregion
}
